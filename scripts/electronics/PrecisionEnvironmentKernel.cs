using Godot;

/// <summary>
/// Batched floor and friction integration for rigid bodies whose constituent
/// geometry does not articulate. Bodies with wheels or moving joints use the
/// contact/transmission orchestration path. No per-body managed/Godot calls.
/// </summary>
[GlobalClass]
public partial class PrecisionEnvironmentKernel : RefCounted
{
    // GDScript owns this wrapper. Release it while the engine's managed
    // runtime is still alive, not from the CLR finalizer after shutdown.
    public void Release() => Dispose();

    private const int ConfigStride = 13;
    private const double ReboundThreshold = 0.4;
    private const int StateStride = 15;
    private double[] _config = System.Array.Empty<double>();
    private double[] _state = System.Array.Empty<double>();
    private int[] _spatial = System.Array.Empty<int>();
    private readonly System.Collections.Generic.List<int> _pairs = new();

    // Config: fixed, friction, rest bottom, mass center X/Z, bounds center XYZ,
    // bounds half extent XYZ, yaw friction acceleration per gravity, restitution.
    // State: offset XYZ, velocity XYZ, yaw, yaw speed, sleeping, AABB XYZ/size.
    public void Configure(double[] config, double[] state)
    {
        _config = (double[])config.Clone();
        _state = (double[])state.Clone();
        _spatial = new int[_config.Length / ConfigStride];
        for (int i = 0; i < _spatial.Length; ++i) { _spatial[i] = i; UpdateBounds(i); }
    }

    public void SetState(int index, Vector3 offset, Vector3 velocity, double yaw, double yawVelocity)
    {
        int s = index * StateStride;
        if (s < 0 || s + StateStride > _state.Length) return;
        _state[s] = offset.X; _state[s + 1] = offset.Y; _state[s + 2] = offset.Z;
        _state[s + 3] = velocity.X; _state[s + 4] = velocity.Y; _state[s + 5] = velocity.Z;
        _state[s + 6] = yaw; _state[s + 7] = yawVelocity; _state[s + 8] = 0;
        UpdateBounds(index);
    }

    public double[] Advance(double dt, double gravity, double floor)
    {
        if (!double.IsFinite(dt) || dt <= 0 || dt > 0.1 || !double.IsFinite(gravity) || !double.IsFinite(floor))
            return _state;
        int count = _config.Length / ConfigStride;
        for (int i = 0; i < count; ++i)
        {
            int c = i * ConfigStride, s = i * StateStride;
            bool fixedBody = _config[c] != 0;
            bool grounded = System.Math.Abs(_state[s + 1] + _config[c + 2] - floor) <= 1e-7;
            if (!fixedBody && !(_state[s + 8] != 0 && grounded))
            {
                _state[s + 4] -= gravity * dt;
                // Resting traction is solved before horizontal integration.
                // An impulse below the static limit must not creep or twist.
                bool supported = grounded && _state[s + 4] <= 0;
                double priorX = _state[s + 3], priorZ = _state[s + 5], priorYaw = _state[s + 7];
                _state[s + 1] += _state[s + 4] * dt;
                if (_state[s + 1] + _config[c + 2] <= floor)
                {
                    _state[s + 1] = floor - _config[c + 2];
                    double incoming = System.Math.Max(0.0, -_state[s + 4]);
                    double outgoing = incoming > ReboundThreshold ? incoming * _config[c + 12] : 0.0;
                    // The friction budget is proportional to the whole normal
                    // impulse, including the rebound contribution.
                    double normalSpeed = System.Math.Max(gravity * dt, incoming + outgoing);
                    _state[s + 4] = outgoing;
                    double vx = _state[s + 3], vz = _state[s + 5];
                    double speed = System.Math.Sqrt(vx * vx + vz * vz);
                    double deceleration = _config[c + 1] * normalSpeed;
                    if (speed <= deceleration) { _state[s + 3] = 0; _state[s + 5] = 0; }
                    else if (speed > 0)
                    {
                        double scale = (speed - deceleration * 0.8) / speed;
                        _state[s + 3] *= scale; _state[s + 5] *= scale;
                    }
                    double yawDrag = _config[c + 11] * normalSpeed;
                    _state[s + 7] = System.Math.CopySign(System.Math.Max(0.0, System.Math.Abs(_state[s + 7]) - yawDrag), _state[s + 7]);
                    _state[s + 8] = System.Math.Abs(_state[s + 3]) + System.Math.Abs(_state[s + 4]) + System.Math.Abs(_state[s + 5]) + System.Math.Abs(_state[s + 7]) < 1e-9 ? 1.0 : 0.0;
                }
                else _state[s + 8] = 0;
                _state[s] += (supported ? _state[s + 3] : priorX) * dt;
                _state[s + 2] += (supported ? _state[s + 5] : priorZ) * dt;
                _state[s + 6] += (supported ? _state[s + 7] : priorYaw) * dt;
            }
            if (fixedBody) _state[s + 8] = 1;
            UpdateBounds(i);
        }
        return _state;
    }

    private void UpdateBounds(int index)
    {
        int c = index * ConfigStride, s = index * StateStride;
        double cosine = System.Math.Cos(_state[s + 6]), sine = System.Math.Sin(_state[s + 6]);
        double dx = _config[c + 5] - _config[c + 3], dz = _config[c + 7] - _config[c + 4];
        double centerX = _config[c + 3] + cosine * dx + sine * dz + _state[s];
        double centerZ = _config[c + 4] - sine * dx + cosine * dz + _state[s + 2];
        double halfX = System.Math.Abs(cosine) * _config[c + 8] + System.Math.Abs(sine) * _config[c + 10];
        double halfZ = System.Math.Abs(sine) * _config[c + 8] + System.Math.Abs(cosine) * _config[c + 10];
        _state[s + 9] = centerX - halfX;
        _state[s + 10] = _config[c + 6] + _state[s + 1] - _config[c + 9];
        _state[s + 11] = centerZ - halfZ;
        _state[s + 12] = 2.0 * halfX; _state[s + 13] = 2.0 * _config[c + 9]; _state[s + 14] = 2.0 * halfZ;
    }

    private int CompareByX(int a, int b)
    {
        int order = _state[a * StateStride + 9].CompareTo(_state[b * StateStride + 9]);
        return order == 0 ? a.CompareTo(b) : order;
    }

    /// <summary>Return only overlapping broad-phase pairs, with no body dictionaries crossing the boundary.</summary>
    public int[] ContactPairs()
    {
        System.Array.Sort(_spatial, CompareByX);
        _pairs.Clear();
        for (int i = 0; i < _spatial.Length; ++i)
        {
            int a = _spatial[i], sa = a * StateStride;
            for (int j = i + 1; j < _spatial.Length; ++j)
            {
                int b = _spatial[j], sb = b * StateStride;
                if (_state[sb + 9] >= _state[sa + 9] + _state[sa + 12]) break;
                if (_config[a * ConfigStride] != 0 && _config[b * ConfigStride] != 0) continue;
                if (_state[sa + 10] >= _state[sb + 10] + _state[sb + 13] || _state[sb + 10] >= _state[sa + 10] + _state[sa + 13]) continue;
                if (_state[sa + 11] >= _state[sb + 11] + _state[sb + 14] || _state[sb + 11] >= _state[sa + 11] + _state[sa + 14]) continue;
                _pairs.Add(a); _pairs.Add(b);
            }
        }
        return _pairs.ToArray();
    }
}
