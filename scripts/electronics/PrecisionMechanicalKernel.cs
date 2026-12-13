using Godot;

/// <summary>
/// Batched implicit integration of already-compiled independent mechanical
/// transmission coordinates. Graph changes belong to the construction path;
/// this numerical hot path performs no Godot Dictionary or node traversal.
/// </summary>
[GlobalClass]
public partial class PrecisionMechanicalKernel : RefCounted
{
    // GDScript owns this wrapper. Release it while the engine's managed
    // runtime is still alive, not from the CLR finalizer after shutdown.
    public void Release() => Dispose();

    private const int MemberStride = 17;
    private const int StateStride = 12;
    private double[] _groups = System.Array.Empty<double>();
    private double[] _members = System.Array.Empty<double>();
    private int[] _worms = System.Array.Empty<int>();
    private double[] _positions = System.Array.Empty<double>();
    private double[] _velocities = System.Array.Empty<double>();
    private double[] _forces = System.Array.Empty<double>();
    private double[] _loads = System.Array.Empty<double>();
    private double[] _servoDamping = System.Array.Empty<double>();
    private double[] _torques = System.Array.Empty<double>();
    private bool[] _locked = System.Array.Empty<bool>();
    private double[] _output = System.Array.Empty<double>();
    private double[] _couplings = System.Array.Empty<double>();

    // Group rows: inertia, viscous damping, dry friction, contradictory flag.
    // Member rows: group, ratio, efficiency, device kind, initial angle, load,
    // max current, Kt, Ke, nominal V, servo torque, speed, gain, min, max,
    // linear flag, reserved. Worm rows: group, count, member indices...
    public void Configure(double[] groups, double[] members, int[] worms)
    {
        _groups = (double[])groups.Clone();
        _members = (double[])members.Clone();
        _worms = (int[])worms.Clone();
        int groupCount = groups.Length / 4, memberCount = members.Length / MemberStride;
        _positions = new double[groupCount];
        _velocities = new double[groupCount];
        _forces = new double[groupCount];
        _loads = new double[groupCount];
        _servoDamping = new double[groupCount];
        _locked = new bool[groupCount];
        _torques = new double[memberCount];
        _output = new double[memberCount * StateStride];
        _couplings = new double[memberCount];
        for (int i = 0; i < memberCount; ++i)
        {
            _output[i * StateStride] = _members[i * MemberStride + 4];
            _couplings[i] = (int)_members[i * MemberStride + 3] == 1 ? _members[i * MemberStride + 8] : 0.0;
        }
    }

    // Input rows: actual current, actual voltage, target angle (NaN = no PWM),
    // manual torque, magnetic reciprocal coupling coefficient.
    public double[] Advance(double[] input, double dt)
    {
        int count = _members.Length / MemberStride;
        if (!double.IsFinite(dt) || dt <= 0 || dt > 0.1 || input.Length != count * 5)
            return _output;
        System.Array.Clear(_forces);
        System.Array.Clear(_loads);
        System.Array.Clear(_servoDamping);
        for (int g = 0; g < _locked.Length; ++g) _locked[g] = _groups[g * 4 + 3] != 0;
        // The speed controller can be much stiffer than a tiny servo rotor's
        // inertia. Treat all servo damping in a transmission implicitly, so
        // a larger electrical or frame timestep cannot make it oscillate.
        for (int i = 0; i < count; ++i)
        {
            int m = i * MemberStride, u = i * 5;
            if ((int)_members[m + 3] != 3 || !double.IsFinite(input[u + 2])) continue;
            double voltage = Finite(input[u + 1]);
            if (voltage < _members[m + 9] * 0.55) continue;
            double limit = _members[m + 10] * System.Math.Clamp(voltage / _members[m + 9], 0.0, 1.25);
            _servoDamping[(int)_members[m]] += limit / System.Math.Max(_members[m + 11], 0.001) *
                _members[m + 1] * _members[m + 1] * _members[m + 2];
        }
        for (int i = 0; i < count; ++i)
        {
            int m = i * MemberStride, s = i * StateStride, u = i * 5;
            int group = (int)_members[m], kind = (int)_members[m + 3];
            double ratio = _members[m + 1], efficiency = System.Math.Max(0.01, _members[m + 2]);
            double current = System.Math.Clamp(Finite(input[u]), -_members[m + 6], _members[m + 6]);
            double voltage = Finite(input[u + 1]);
            double applied = Finite(input[u + 3]);
            if (kind == 1) applied += _members[m + 7] * current;
            else if (kind == 2) applied += Finite(input[u + 4]) * current;
            else if (kind == 3 && voltage >= _members[m + 9] * 0.55 && double.IsFinite(input[u + 2]))
            {
                double target = System.Math.Clamp(input[u + 2], _members[m + 13], _members[m + 14]);
                double speed = _members[m + 11];
                double desired = System.Math.Clamp((target - _output[s]) * _members[m + 12], -speed, speed);
                double limit = _members[m + 10] * System.Math.Clamp(voltage / _members[m + 9], 0.0, 1.25);
                double stability = 1.0 + dt * _servoDamping[group] / System.Math.Max(1e-10, _groups[group * 4]);
                applied += System.Math.Clamp((desired - _output[s + 1]) * limit / System.Math.Max(speed, 0.001) / stability, -limit, limit);
            }
            _torques[i] = applied;
            _couplings[i] = kind == 1 ? _members[m + 8] : kind == 2 ? Finite(input[u + 4]) : 0;
            _forces[group] += applied * ratio * efficiency;
            _loads[group] += _members[m + 5] * System.Math.Abs(ratio) / efficiency;
            _output[s + 3] = applied;
            _output[s + 4] = _members[m + 5];
            _output[s + 5] = current;
            _output[s + 6] = voltage * current;
        }
        for (int w = 0; w + 1 < _worms.Length;)
        {
            int group = _worms[w++], members = _worms[w++];
            double drive = 0;
            for (int i = 0; i < members; ++i) drive += System.Math.Abs(_torques[_worms[w++]]);
            if (drive < 1e-10 && System.Math.Abs(_forces[group]) > 1e-10) _locked[group] = true;
        }
        for (int g = 0; g < _positions.Length; ++g)
        {
            if (_locked[g]) { _velocities[g] = 0; _forces[g] = 0; continue; }
            double inertia = System.Math.Max(1e-10, _groups[g * 4]);
            double impulse = _forces[g] + inertia * _velocities[g] / dt;
            double dry = System.Math.Min(System.Math.Abs(impulse), _groups[g * 4 + 2] + _loads[g]) * System.Math.Sign(impulse);
            _velocities[g] = System.Math.Clamp((inertia * _velocities[g] + dt * (_forces[g] - dry)) /
                (inertia + dt * _groups[g * 4 + 1]), -100000.0, 100000.0);
            _positions[g] += dt * _velocities[g];
        }
        // Stop the entire connected transmission when any member reaches its
        // travel limit; all member poses are then reconstructed from one state.
        for (int i = 0; i < count; ++i)
        {
            int m = i * MemberStride, group = (int)_members[m];
            double value = _members[m + 4] + _members[m + 1] * _positions[group];
            if (value < _members[m + 13] || value > _members[m + 14])
            {
                _positions[group] = (System.Math.Clamp(value, _members[m + 13], _members[m + 14]) - _members[m + 4]) / _members[m + 1];
                _velocities[group] = 0;
                _locked[group] = true;
            }
        }
        for (int i = 0; i < count; ++i)
        {
            int m = i * MemberStride, s = i * StateStride, group = (int)_members[m];
            double ratio = _members[m + 1], angle = _members[m + 4] + ratio * _positions[group];
            double omega = ratio * _velocities[group];
            bool linear = _members[m + 15] != 0;
            _output[s] = linear ? 0 : angle;
            _output[s + 1] = linear ? 0 : omega;
            _output[s + 2] = linear ? 0 : omega * 60.0 / (2.0 * System.Math.PI);
            _output[s + 7] = _forces[group] * _members[m + 2] / ratio;
            _output[s + 8] = _locked[group] ? 1.0 : 0.0;
            _output[s + 9] = linear ? angle : 0;
            _output[s + 10] = linear ? omega : 0;
            int kind = (int)_members[m + 3];
            _output[s + 11] = (kind == 1 ? _members[m + 8] : kind == 2 ? Finite(input[i * 5 + 4]) : 0) * omega;
        }
        return _output;
    }

    public double[] SetCoordinates(double[] coordinates)
    {
        if (coordinates.Length != _positions.Length * 2) return _output;
        for (int g = 0; g < _positions.Length; ++g)
        {
            _positions[g] = Finite(coordinates[g * 2]);
            _velocities[g] = Finite(coordinates[g * 2 + 1]);
        }
        RefreshKinematics();
        return _output;
    }

    public double[] ApplyImpulse(int member, double impulse)
    {
        if (member < 0 || member >= _torques.Length || !double.IsFinite(impulse)) return _output;
        int m = member * MemberStride, group = (int)_members[m];
        if (!_locked[group])
            _velocities[group] += _members[m + 1] * impulse / System.Math.Max(1e-10, _groups[group * 4]);
        RefreshKinematics();
        return _output;
    }

    public double[] StopAtAngle(int member, double angle)
    {
        if (member < 0 || member >= _torques.Length || !double.IsFinite(angle)) return _output;
        int m = member * MemberStride, group = (int)_members[m];
        _positions[group] = (angle - _members[m + 4]) / _members[m + 1];
        _velocities[group] = 0;
        _locked[group] = true;
        RefreshKinematics();
        return _output;
    }

    private void RefreshKinematics()
    {
        for (int i = 0; i < _torques.Length; ++i)
        {
            int m = i * MemberStride, s = i * StateStride, group = (int)_members[m];
            double value = _members[m + 4] + _members[m + 1] * _positions[group];
            double speed = _members[m + 1] * _velocities[group];
            bool linear = _members[m + 15] != 0;
            _output[s] = linear ? 0 : value;
            _output[s + 1] = linear ? 0 : speed;
            _output[s + 2] = linear ? 0 : speed * 60.0 / (2.0 * System.Math.PI);
            _output[s + 8] = _locked[group] ? 1.0 : 0.0;
            _output[s + 9] = linear ? value : 0;
            _output[s + 10] = linear ? speed : 0;
            _output[s + 11] = _couplings[i] * speed;
        }
    }

    private static double Finite(double value) => double.IsFinite(value) ? value : 0.0;

    // Each row: position, velocity, inertia/mass, damping, force, dry friction.
    // Each result: updated position, updated velocity.
    public double[] Integrate(double[] input, double dt)
    {
        if (!double.IsFinite(dt) || dt <= 0.0 || dt > 0.1 || input.Length % 6 != 0)
            return System.Array.Empty<double>();
        var output = new double[input.Length / 3];
        for (int offset = 0, row = 0; offset < input.Length; offset += 6, row += 2)
        {
            double position = input[offset], velocity = input[offset + 1];
            double inertia = System.Math.Max(1e-10, input[offset + 2]);
            double damping = System.Math.Max(0, input[offset + 3]);
            double force = input[offset + 4], friction = System.Math.Max(0, input[offset + 5]);
            double impulse = force + inertia * velocity / dt;
            double dry = System.Math.Min(System.Math.Abs(impulse), friction) * System.Math.Sign(impulse);
            double next = (inertia * velocity + dt * (force - dry)) / (inertia + dt * damping);
            next = System.Math.Clamp(next, -100000.0, 100000.0);
            output[row] = position + dt * next;
            output[row + 1] = next;
        }
        return output;
    }
}
