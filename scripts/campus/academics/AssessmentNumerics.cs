#nullable enable
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using Godot;
using GDictionary = Godot.Collections.Dictionary;

/// <summary>Bounded, deterministic assessment calculations. Model-authored keys are never inputs.
/// The same normalized inputs produce both the printed problem and its independently calculated key.</summary>
public partial class AssessmentNumerics : RefCounted
{
    public void Release() => Dispose();
    // Grading does not need prompt construction or a dictionary of authoring
    // metadata for every expression. Keep its actual caller path scalar.
    public double EvaluateScalar(string expression, string angleUnit)
    {
        try
        {
            if (angleUnit is not ("degrees" or "radians")) return double.NaN;
            double value = new Arithmetic(expression, angleUnit == "degrees" ? Math.PI / 180 : 1).Evaluate();
            return double.IsFinite(value) && Math.Abs(value) <= 1e12 && (value == 0 || Math.Abs(value) >= 1e-100) ? value : double.NaN;
        }
        catch (Exception error) when (error is ArgumentException or OverflowException)
        { return double.NaN; }
    }

    public GDictionary Solve(GDictionary task)
    {
        try
        {
            string operation = Text(task, "operation");
            var p = task.TryGetValue("parameters", out var raw) && raw.VariantType == Variant.Type.Dictionary
                ? raw.AsGodotDictionary() : new GDictionary();
            double value;
            string prompt, unit = "", method;
            switch (operation)
            {
                case "ohm_current":
                case "ohm_voltage":
                case "ohm_resistance":
                {
                    if (operation == "ohm_current")
                    {
                        double v = Positive(p, "voltage", 1000), r = Positive(p, "resistance", 1e8);
                        value = v / r; unit = "A"; prompt = $"An ideal DC source applies {F(v)} V across {F(r)} Ω. Calculate the current in amperes.";
                    }
                    else if (operation == "ohm_voltage")
                    {
                        double i = Positive(p, "current", 1000), r = Positive(p, "resistance", 1e8);
                        value = i * r; unit = "V"; prompt = $"A current of {F(i)} A flows through {F(r)} Ω. Calculate the voltage in volts.";
                    }
                    else
                    {
                        double v = Positive(p, "voltage", 1000), i = Positive(p, "current", 1000);
                        value = v / i; unit = "Ω"; prompt = $"A resistor carries {F(i)} A with {F(v)} V across it. Calculate the resistance in ohms.";
                    }
                    method = "Use V = IR, isolate the requested quantity, and substitute the given values in base SI units.";
                    break;
                }
                case "dc_power":
                case "dc_energy":
                {
                    double v = Positive(p, "voltage", 1000), i = Positive(p, "current", 1000);
                    value = v * i; unit = "W"; prompt = $"A DC device draws {F(i)} A at {F(v)} V. Calculate its power in watts.";
                    method = "Power is voltage multiplied by current: P = VI.";
                    if (operation == "dc_energy")
                    {
                        double t = Positive(p, "seconds", 86400); value *= t; unit = "J";
                        prompt = $"A DC device draws {F(i)} A at {F(v)} V for {F(t)} s. Calculate the energy in joules.";
                        method += " Then multiply the power by time in seconds: E = Pt.";
                    }
                    break;
                }
                case "series_resistance":
                case "parallel_resistance":
                {
                    double[] resistors = Numbers(p, "resistors", 2, 6);
                    if (resistors.Any(x => x <= 0)) throw new ArgumentException("Resistances must be positive.");
                    bool parallel = operation == "parallel_resistance";
                    value = parallel ? 1 / resistors.Sum(x => 1 / x) : resistors.Sum(); unit = "Ω";
                    prompt = $"Ideal resistors of {string.Join(", ", resistors.Select(x => F(x) + " Ω"))} are connected in {(parallel ? "parallel" : "series")}. Calculate their equivalent resistance.";
                    method = parallel ? "Add the reciprocals of the branch resistances, then take the reciprocal of that sum." : "Series resistances add directly.";
                    break;
                }
                case "resistance_tolerance":
                {
                    double nominal = Positive(p, "nominal", 1e8), percent = Positive(p, "tolerance_percent", 50);
                    string bound = Text(p, "bound");
                    if (bound is not ("lower" or "upper")) throw new ArgumentException("Choose a lower or upper tolerance limit.");
                    value = nominal * (1 + (bound == "upper" ? 1 : -1) * percent / 100); unit = "Ω";
                    prompt = $"A resistor is nominally {F(nominal)} Ω with ±{F(percent)}% tolerance. Find its {bound} allowed resistance in ohms.";
                    method = "Convert the tolerance percentage to a fraction, then calculate Rnom(1−t) or Rnom(1+t).";
                    break;
                }
                case "voltage_divider":
                case "current_divider":
                {
                    double r1 = Positive(p, "r1", 1e8), r2 = Positive(p, "r2", 1e8);
                    if (operation == "voltage_divider")
                    {
                        double voltage = Positive(p, "voltage", 1000);
                        value = voltage * r2 / (r1 + r2); unit = "V";
                        prompt = $"An ideal {F(voltage)} V DC source supplies R1 = {F(r1)} Ω in series with R2 = {F(r2)} Ω. An unloaded output is measured across R2. Find that voltage.";
                        method = "The series current is Vs/(R1+R2); multiplying it by R2 gives Vout = Vs R2/(R1+R2).";
                    }
                    else
                    {
                        double current = Positive(p, "current", 1000);
                        value = current * r2 / (r1 + r2); unit = "A";
                        prompt = $"A total DC current of {F(current)} A splits between R1 = {F(r1)} Ω and R2 = {F(r2)} Ω in parallel. Find the current through R1.";
                        method = "Parallel currents divide inversely to resistance: I1 = Itotal R2/(R1+R2).";
                    }
                    break;
                }
                case "series_parallel_current":
                {
                    double voltage = Positive(p, "voltage", 1000), series = Positive(p, "series_resistance", 1e8);
                    double[] branches = Numbers(p, "branches", 2, 5);
                    if (branches.Any(x => x <= 0)) throw new ArgumentException("Branch resistances must be positive.");
                    int selected = Integer(p, "branch", -1, branches.Length - 1);
                    double parallel = 1 / branches.Sum(x => 1 / x), total = voltage / (series + parallel);
                    value = selected < 0 ? total : total * parallel / branches[selected]; unit = "A";
                    prompt = $"A {F(voltage)} V DC source supplies {F(series)} Ω in series with a parallel group whose branch resistances are {string.Join(", ", branches.Select(F))} Ω. Find {(selected < 0 ? "the source current" : $"the current in branch {selected + 1} (counted in the listed order)")} in amperes.";
                    method = "Reduce the parallel group by reciprocal addition, add the series resistance, and find source current. For a branch, first find the parallel-group voltage and divide by that branch resistance.";
                    break;
                }
                case "thevenin_load":
                case "maximum_power_transfer":
                {
                    double voltage = Positive(p, "voltage", 1000), resistance = Positive(p, "resistance", 1e8);
                    if (operation == "thevenin_load")
                    {
                        double load = Positive(p, "load", 1e8);
                        value = voltage * load / (resistance + load); unit = "V";
                        prompt = $"A DC Thévenin equivalent has Vth = {F(voltage)} V and Rth = {F(resistance)} Ω. A {F(load)} Ω load is connected. Find the load voltage.";
                        method = "The Thévenin resistance and load are in series, so Vload = Vth Rload/(Rth+Rload).";
                    }
                    else
                    {
                        value = voltage * voltage / (4 * resistance); unit = "W";
                        prompt = $"A DC Thévenin equivalent has Vth = {F(voltage)} V and Rth = {F(resistance)} Ω. Find the maximum load power when a positive resistive load can be chosen freely, ignoring component ratings.";
                        method = "Maximum power occurs at Rload = Rth; substitute into Vth² Rload/(Rth+Rload)² to obtain Vth²/(4Rth).";
                    }
                    break;
                }
                case "efficiency":
                {
                    double input = Positive(p, "input_power", 1e9), output = Positive(p, "output_power", 1e9);
                    if (output > input) throw new ArgumentException("Passive-device output power cannot exceed input power.");
                    value = 100 * output / input; unit = "%";
                    prompt = $"A device receives {F(input)} W and delivers {F(output)} W of useful output. Find its efficiency as a percentage.";
                    method = "Efficiency compares like quantities: η = Pout/Pin; multiply by 100 for percent.";
                    break;
                }
                case "ac_real_power":
                case "three_phase_power":
                {
                    double voltage = Positive(p, "voltage", 1e6), current = Positive(p, "current", 1e6);
                    if (operation == "ac_real_power")
                    {
                        double phase = Number(p, "phase_degrees", 90);
                        value = Math.Abs(phase) == 90 ? 0 : voltage * current * Math.Cos(phase * Math.PI / 180); unit = "W";
                        prompt = $"A sinusoidal single-phase load has {F(voltage)} V RMS, {F(current)} A RMS and voltage-minus-current phase angle {F(phase)} degrees. Find its average real power.";
                        method = "For sinusoidal steady state, real power is Vrms Irms cos(φ), using the phase difference between voltage and current.";
                    }
                    else
                    {
                        double factor = Number(p, "power_factor", 1);
                        if (factor < 0) throw new ArgumentException("Use a nonnegative load power factor.");
                        value = Math.Sqrt(3) * voltage * current * factor; unit = "W";
                        prompt = $"A balanced sinusoidal three-phase load has line-to-line voltage {F(voltage)} V RMS, line current {F(current)} A RMS and power factor {F(factor)}. Find its total real power.";
                        method = "For a balanced load, Ptotal = √3 VL IL PF, using line quantities.";
                    }
                    break;
                }
                case "shaft_power":
                {
                    double torque = Positive(p, "torque", 1e6), speed = Positive(p, "speed_rpm", 1e6);
                    value = torque * speed * Math.Tau / 60; unit = "W";
                    prompt = $"A shaft delivers {F(torque)} N·m of torque at {F(speed)} rpm. Find its mechanical output power in watts.";
                    method = "Convert rpm to angular speed in radians per second: ω = 2πn/60; then Pshaft = Tω.";
                    break;
                }
                case "motor_slip":
                {
                    double frequency = Positive(p, "frequency", 1e5), rotor = Number(p, "rotor_rpm", 1e6);
                    int poles = Integer(p, "poles", 2, 32);
                    if (poles % 2 != 0) throw new ArgumentException("Pole count must be even.");
                    double synchronous = 120 * frequency / poles;
                    if (rotor < 0 || rotor > synchronous) throw new ArgumentException("This task describes positive-slip motoring.");
                    value = 100 * (synchronous - rotor) / synchronous; unit = "%";
                    prompt = $"An induction motor with {poles} poles is supplied at {F(frequency)} Hz and turns at {F(rotor)} rpm. Find its slip as a percentage.";
                    method = "Find ns = 120f/poles, then calculate 100(ns−nr)/ns. Rotor speed and synchronous speed must use the same units.";
                    break;
                }
                case "faraday_voltage":
                {
                    int turns = Integer(p, "turns", 1, 1000000);
                    double flux = Number(p, "flux_change", 1e6), seconds = Positive(p, "seconds", 86400);
                    value = Math.Abs(turns * flux / seconds); unit = "V";
                    prompt = $"The magnetic flux through each turn of a {turns}-turn coil changes by {F(flux)} Wb in {F(seconds)} s. Find the magnitude of its average induced voltage, ignoring leakage flux.";
                    method = "The average induced-voltage magnitude is N|ΔΦ/Δt|. Its polarity follows Lenz's law, but this question requests magnitude only.";
                    break;
                }
                case "flux_density":
                {
                    double flux = Number(p, "flux", 1e6), area = Positive(p, "area", 1e6);
                    value = flux / area; unit = "T";
                    prompt = $"A uniform perpendicular magnetic flux of {F(flux)} Wb passes through area {F(area)} m². Find the flux density in teslas.";
                    method = "For uniform flux perpendicular to the area, B = Φ/A, using webers and square metres.";
                    break;
                }
                case "period":
                case "frequency":
                {
                    bool period = operation == "period"; double given = Positive(p, period ? "frequency" : "period", 1e9);
                    value = 1 / given; unit = period ? "s" : "Hz";
                    prompt = period ? $"A repeating waveform has frequency {F(given)} Hz. Calculate its period in seconds."
                        : $"A repeating waveform has period {F(given)} s. Calculate its frequency in hertz.";
                    method = "Frequency and period are reciprocals: f = 1/T.";
                    break;
                }
                case "sine_rms":
                case "sine_peak":
                {
                    bool rms = operation == "sine_rms"; double given = Positive(p, rms ? "peak" : "rms", 1e6);
                    value = rms ? given / Math.Sqrt(2) : given * Math.Sqrt(2); unit = "V";
                    prompt = $"A pure sinusoidal voltage has {(rms ? "peak" : "RMS")} value {F(given)} V. Find its {(rms ? "RMS" : "peak")} value in volts.";
                    method = "For a pure sine wave, Vrms = Vpeak/√2.";
                    break;
                }
                case "capacitive_reactance":
                case "inductive_reactance":
                {
                    bool capacitor = operation == "capacitive_reactance";
                    double f = Positive(p, "frequency", 1e9), component = Positive(p, capacitor ? "capacitance" : "inductance", 1e6);
                    value = capacitor ? 1 / (Math.Tau * f * component) : Math.Tau * f * component; unit = "Ω";
                    prompt = $"At {F(f)} Hz, find the magnitude of the {(capacitor ? "capacitive" : "inductive")} reactance of an ideal {F(component)} {(capacitor ? "F capacitor" : "H inductor")}. Give ohms.";
                    method = capacitor ? "Use Xc = 1/(2πfC), with capacitance in farads." : "Use XL = 2πfL, with inductance in henries.";
                    break;
                }
                case "series_impedance":
                case "impedance_phase":
                {
                    double r = Positive(p, "resistance", 1e8), x = Number(p, "reactance", 1e8);
                    bool phase = operation == "impedance_phase";
                    value = phase ? Math.Atan2(x, r) * 180 / Math.PI : Math.Sqrt(r * r + x * x); unit = phase ? "degrees" : "Ω";
                    prompt = $"A series impedance is Z = {F(r)} + j({F(x)}) Ω. Find its {(phase ? "phase angle in degrees" : "magnitude in ohms")}. Positive reactance is inductive.";
                    method = phase ? "Use atan2(X,R), retaining the sign of reactance, and convert radians to degrees." : "The magnitude is √(R² + X²).";
                    break;
                }
                case "transformer_voltage":
                {
                    double v = Positive(p, "primary_voltage", 1e6), np = Positive(p, "primary_turns", 1e6), ns = Positive(p, "secondary_turns", 1e6);
                    value = v * ns / np; unit = "V";
                    prompt = $"An ideal transformer has {F(np)} primary turns and {F(ns)} secondary turns. The primary is supplied with {F(v)} V RMS. Find the secondary RMS voltage.";
                    method = "An ideal transformer satisfies Vs/Vp = Ns/Np.";
                    break;
                }
                case "wye_line_voltage":
                case "delta_line_current":
                {
                    bool wye = operation == "wye_line_voltage"; double given = Positive(p, wye ? "phase_voltage" : "phase_current", 1e6);
                    value = Math.Sqrt(3) * given; unit = wye ? "V" : "A";
                    prompt = wye ? $"A balanced three-phase wye system has phase voltage {F(given)} V RMS. Find the line voltage."
                        : $"A balanced three-phase delta load has phase current {F(given)} A RMS. Find the line current.";
                    method = wye ? "In balanced wye, VL = √3 Vphase." : "In balanced delta, IL = √3 Iphase.";
                    break;
                }
                case "synchronous_speed":
                {
                    double f = Positive(p, "frequency", 1e5); int poles = Integer(p, "poles", 2, 32);
                    if (poles % 2 != 0) throw new ArgumentException("Pole count must be even.");
                    value = 120 * f / poles; unit = "rpm";
                    prompt = $"An AC machine has {poles} poles and supply frequency {F(f)} Hz. Find its synchronous speed in rpm.";
                    method = "Synchronous speed in rpm is ns = 120f/poles.";
                    break;
                }
                case "linear_equation":
                {
                    double a = Number(p, "a"), b = Number(p, "b"), c = Number(p, "c"); Nonzero(a);
                    value = (c - b) / a; prompt = $"Solve {F(a)}x + ({F(b)}) = {F(c)} for x.";
                    method = "Subtract the constant from both sides, then divide by the nonzero coefficient of x.";
                    break;
                }
                case "quadratic_root":
                {
                    double a = Number(p, "a"), b = Number(p, "b"), c = Number(p, "c"); Nonzero(a);
                    double discriminant = b * b - 4 * a * c;
                    if (discriminant < 0) throw new ArgumentException("This question requests real roots.");
                    // Avoid cancellation when |b| is much larger than one root.
                    double q = -.5 * (b + Math.CopySign(Math.Sqrt(discriminant), b));
                    double root1 = q == 0 ? 0 : q / a, root2 = q == 0 ? 0 : c / q;
                    string target = Text(p, "root");
                    if (target is not ("smaller" or "larger")) throw new ArgumentException("Choose smaller or larger root.");
                    value = target == "smaller" ? Math.Min(root1, root2) : Math.Max(root1, root2);
                    prompt = $"Find the {target} real root of {F(a)}x² + ({F(b)})x + ({F(c)}) = 0. A repeated root is allowed.";
                    method = "Calculate b² − 4ac, use the quadratic formula for both roots, then select the requested root.";
                    break;
                }
                case "determinant":
                {
                    double[] entries = Numbers(p, "entries", 4, 9);
                    if (entries.Length is not (4 or 9)) throw new ArgumentException("Use four or nine row-major entries.");
                    value = entries.Length == 4 ? entries[0] * entries[3] - entries[1] * entries[2]
                        : entries[0] * (entries[4] * entries[8] - entries[5] * entries[7]) - entries[1] * (entries[3] * entries[8] - entries[5] * entries[6]) + entries[2] * (entries[3] * entries[7] - entries[4] * entries[6]);
                    int side = entries.Length == 4 ? 2 : 3;
                    prompt = "Find the determinant of the matrix with rows " + string.Join("; ", Enumerable.Range(0, side).Select(row => "[" + string.Join(", ", entries.Skip(row * side).Take(side).Select(F)) + "]")) + ".";
                    method = side == 2 ? "For [[a,b],[c,d]], det = ad − bc." : "Expand along the first row with alternating cofactor signs +, −, +.";
                    break;
                }
                case "combination":
                case "binomial_probability":
                {
                    int n = Integer(p, "n", 1, 30), k = Integer(p, "k", 0, n);
                    value = Choose(n, k);
                    prompt = $"How many unordered selections of {k} different objects can be made from {n} distinct objects without replacement?";
                    method = "Use C(n,k) = n!/[k!(n−k)!]. Order does not matter.";
                    if (operation == "binomial_probability")
                    {
                        double probability = Number(p, "probability", 1);
                        if (probability < 0 || probability > 1) throw new ArgumentException("Probability must be between zero and one.");
                        value *= Math.Pow(probability, k) * Math.Pow(1 - probability, n - k);
                        prompt = $"There are {n} independent trials, each with success probability {F(probability)}. Find the probability of exactly {k} successes, as a decimal.";
                        method = "For independent trials with constant p, P(X=k)=C(n,k)p^k(1−p)^(n−k).";
                    }
                    break;
                }
                case "right_triangle":
                {
                    double angle = Positive(p, "angle_degrees", 89.99), hypotenuse = Positive(p, "hypotenuse");
                    string side = Text(p, "side"); if (side is not ("opposite" or "adjacent")) throw new ArgumentException("Choose opposite or adjacent.");
                    value = hypotenuse * (side == "opposite" ? Math.Sin(angle * Math.PI / 180) : Math.Cos(angle * Math.PI / 180));
                    prompt = $"A right triangle has hypotenuse {F(hypotenuse)} and an acute angle of {F(angle)} degrees. Find the side {side} to that angle.";
                    method = side == "opposite" ? "sin(θ) = opposite/hypotenuse." : "cos(θ) = adjacent/hypotenuse.";
                    break;
                }
                case "degrees_radians":
                {
                    double angle = Number(p, "angle"); string from = Text(p, "from");
                    if (from is not ("degrees" or "radians")) throw new ArgumentException("State the angle unit.");
                    value = from == "degrees" ? angle * Math.PI / 180 : angle * 180 / Math.PI; unit = from == "degrees" ? "rad" : "degrees";
                    prompt = $"Convert {F(angle)} {from} to {(from == "degrees" ? "radians" : "degrees")}.";
                    method = "One full revolution is 360 degrees = 2π radians.";
                    break;
                }
                case "complex_magnitude":
                case "complex_argument":
                {
                    double real = Number(p, "real"), imag = Number(p, "imaginary"); bool phase = operation == "complex_argument";
                    if (phase && real == 0 && imag == 0) throw new ArgumentException("The zero vector has no unique argument.");
                    value = phase ? Math.Atan2(imag, real) * 180 / Math.PI : Math.Sqrt(real * real + imag * imag); unit = phase ? "degrees" : "";
                    prompt = $"For z = {F(real)} + j({F(imag)}), find its {(phase ? "principal argument in degrees, from −180 to 180" : "magnitude")}.";
                    method = phase ? "Use atan2(imaginary,real) to retain the correct quadrant." : "Magnitude is √(real² + imaginary²), a nonnegative distance.";
                    break;
                }
                case "mean":
                case "median":
                {
                    double[] data = Numbers(p, "values", 3, 20); bool mean = operation == "mean";
                    var ordered = data.OrderBy(x => x).ToArray(); int middle = ordered.Length / 2;
                    value = mean ? data.Average() : ordered.Length % 2 == 0 ? (ordered[middle - 1] + ordered[middle]) / 2 : ordered[middle];
                    prompt = $"Find the {(mean ? "arithmetic mean" : "median")} of these readings: {string.Join(", ", data.Select(F))}.";
                    method = mean ? "Add all readings and divide by their count." : "Sort the readings; use the middle value, or average the two middle values for an even count.";
                    break;
                }
                case "binary_decimal":
                {
                    string digits = Text(p, "binary");
                    if (digits.Length is < 2 or > 12 || digits.Any(x => x is not ('0' or '1'))) throw new ArgumentException("Use a 2–12 bit unsigned binary value.");
                    value = Convert.ToInt32(digits, 2);
                    prompt = $"Convert the unsigned binary number {digits}₂ to decimal.";
                    method = "Sum the place values of its set bits: each position contributes a power of two.";
                    break;
                }
                case "evaluate":
                {
                    string expression = Text(p, "expression"), angle = Text(p, "angle_unit");
                    if (angle is not ("degrees" or "radians")) throw new ArgumentException("Specify degrees or radians.");
                    var parser = new Arithmetic(expression, angle == "degrees" ? Math.PI / 180 : 1);
                    value = parser.Evaluate();
                    prompt = $"Evaluate {expression}. Trigonometric angles, if present, are in {angle}.";
                    method = "Respect brackets and powers before multiplication, division, addition and subtraction. Retain precision until the final answer.";
                    return Success(value, unit, prompt, method, parser.Functions.ToArray());
                }
                default: throw new ArgumentException("Unsupported assessment calculation.");
            }
            return Success(value, unit, prompt, method, Array.Empty<string>());
        }
        catch (Exception error) when (error is ArgumentException or OverflowException or InvalidCastException)
        { return new GDictionary { ["ok"] = false, ["error"] = error.Message }; }
    }

    private static GDictionary Success(double value, string unit, string prompt, string method, string[] functions)
    {
        if (!double.IsFinite(value) || Math.Abs(value) > 1e12 || value != 0 && Math.Abs(value) < 1e-100) throw new ArgumentException("Result is outside the bounded finite assessment range.");
        return new GDictionary { ["ok"] = true, ["answer"] = value, ["unit"] = unit, ["prompt"] = prompt, ["explanation"] = method, ["functions"] = functions };
    }
    private static string Text(GDictionary p, string key) => p.TryGetValue(key, out var v) && v.VariantType == Variant.Type.String ? v.AsString() : throw new ArgumentException("Missing text field: " + key);
    private static double Number(GDictionary p, string key, double maximum = 1e6)
    {
        if (!p.TryGetValue(key, out var v) || v.VariantType is not (Variant.Type.Int or Variant.Type.Float)) throw new ArgumentException("Missing numerical field: " + key);
        double n = v.AsDouble();
        if (!double.IsFinite(n) || Math.Abs(n) > maximum || n != 0 && Math.Abs(n) < 1e-100) throw new ArgumentException("Numerical field is outside range: " + key);
        return double.Parse(F(n), CultureInfo.InvariantCulture);
    }
    private static double Positive(GDictionary p, string key, double maximum = 1e6)
    { double n = Number(p, key, maximum); if (n <= 0) throw new ArgumentException(key + " must be positive."); return n; }
    private static int Integer(GDictionary p, string key, int minimum, int maximum)
    { double n = Number(p, key, maximum); if (n != Math.Truncate(n) || n < minimum) throw new ArgumentException("Expected bounded integer: " + key); return (int)n; }
    private static double[] Numbers(GDictionary p, string key, int minimum, int maximum)
    {
        if (!p.TryGetValue(key, out var v) || v.VariantType != Variant.Type.Array) throw new ArgumentException("Expected an array: " + key);
        var data = v.AsGodotArray(); if (data.Count < minimum || data.Count > maximum) throw new ArgumentException("Invalid array length.");
        var result = new double[data.Count];
        for (int i = 0; i < data.Count; i++) result[i] = Number(new GDictionary { ["value"] = data[i] }, "value");
        return result;
    }
    private static void Nonzero(double n) { if (Math.Abs(n) < 1e-12) throw new ArgumentException("The coefficient must be nonzero."); }
    private static string F(double n) => n.ToString("G10", CultureInfo.InvariantCulture);
    private static double Choose(int n, int k)
    { double result = 1; for (int i = 1; i <= Math.Min(k, n - k); i++) result = result * (n - i + 1) / i; return result; }

    // Deliberately small mathematical grammar, not an engine Expression or executable code.
    private sealed class Arithmetic
    {
        private readonly string text; private readonly double angle; private int at, nodes;
        public HashSet<string> Functions { get; } = new();
        public Arithmetic(string text, double angle)
        { if (text.Length is < 1 or > 180) throw new ArgumentException("Expression length is invalid."); this.text = text; this.angle = angle; }
        public double Evaluate()
        { double n = Sum(0); Space(); if (at != text.Length || !double.IsFinite(n)) throw new ArgumentException("Undefined or invalid mathematical expression."); return n; }
        private void Space() { while (at < text.Length && char.IsWhiteSpace(text[at])) at++; }
        private bool Take(char c) { Space(); if (at >= text.Length || text[at] != c) return false; at++; return true; }
        private void Bound(int depth) { if (++nodes > 128 || depth > 20) throw new ArgumentException("Expression is too complex."); }
        private double Sum(int depth)
        { Bound(depth); double n = Product(depth + 1); while (true) { if (Take('+')) n += Product(depth + 1); else if (Take('-')) n -= Product(depth + 1); else return n; } }
        private double Product(int depth)
        { double n = Unary(depth + 1); while (true) { if (Take('*')) { double d = Unary(depth + 1), product = n * d; if (product == 0 && n != 0 && d != 0) throw new ArgumentException("Product underflows supported precision."); n = product; } else if (Take('/')) { double d = Unary(depth + 1); if (d == 0) throw new ArgumentException("Division by zero."); double quotient = n / d; if (quotient == 0 && n != 0) throw new ArgumentException("Quotient underflows supported precision."); n = quotient; } else return n; } }
        private double Unary(int depth)
        { Bound(depth); if (Take('+')) return Unary(depth + 1); if (Take('-')) return -Unary(depth + 1); return Power(depth + 1); }
        private double Power(int depth)
        { double n = Atom(depth + 1); if (Take('^')) { double exponent = Unary(depth + 1); if (Math.Abs(exponent) > 1000) throw new ArgumentException("Exponent exceeds bound."); if (n == 0 && exponent <= 0) throw new ArgumentException("Zero to a nonpositive power is undefined in this real-valued course convention."); double power = Math.Pow(n, exponent); if (power == 0 && n != 0) throw new ArgumentException("Power underflows supported precision."); n = power; } return n; }
        private double Trig(double x, bool cosine)
        {
            double quarter = x / (angle == 1 ? Math.PI / 2 : 90);
            if (double.IsFinite(quarter) && Math.Abs(quarter) < 1e12 && quarter == Math.Truncate(quarter))
            {
                int quadrant = ((int)(quarter % 4) + 4) % 4;
                return cosine ? new double[] { 1, 0, -1, 0 }[quadrant] : new double[] { 0, 1, 0, -1 }[quadrant];
            }
            return cosine ? Math.Cos(x * angle) : Math.Sin(x * angle);
        }
        private double Atom(int depth)
        {
            Bound(depth); Space();
            if (Take('(')) { double n = Sum(depth + 1); if (!Take(')')) throw new ArgumentException("Unclosed brackets."); return n; }
            if (at < text.Length && char.IsLetter(text[at]))
            {
                int start = at; while (at < text.Length && char.IsLetterOrDigit(text[at])) at++;
                string name = text[start..at].ToLowerInvariant();
                if (name == "pi") return Math.PI;
                if (name == "e") return Math.E;
                if (!Take('(')) throw new ArgumentException("Unknown constant or variable.");
                double x = Sum(depth + 1); if (!Take(')')) throw new ArgumentException("Unclosed function.");
                Functions.Add(name);
                return name switch
                {
                    "sin" => Trig(x, false), "cos" => Trig(x, true), "tan" => Math.Abs(Trig(x, true)) < 1e-12 ? throw new ArgumentException("Tangent is undefined.") : Trig(x, false) / Trig(x, true),
                    "asin" => Math.Asin(x) / angle, "acos" => Math.Acos(x) / angle, "atan" => Math.Atan(x) / angle,
                    "sqrt" => Math.Sqrt(x), "abs" => Math.Abs(x), "ln" => Math.Log(x), "log10" => Math.Log10(x), "exp" => Math.Exp(x) == 0 ? throw new ArgumentException("Exponential underflows supported precision.") : Math.Exp(x),
                    _ => throw new ArgumentException("Unsupported mathematical function.")
                };
            }
            int begin = at;
            while (at < text.Length && (char.IsDigit(text[at]) || text[at] == '.')) at++;
            if (at < text.Length && (text[at] == 'e' || text[at] == 'E'))
            { at++; if (at < text.Length && (text[at] == '+' || text[at] == '-')) at++; while (at < text.Length && char.IsDigit(text[at])) at++; }
            if (!double.TryParse(text[begin..at], NumberStyles.Float, CultureInfo.InvariantCulture, out double number) || !double.IsFinite(number) || Math.Abs(number) > 1e12)
                throw new ArgumentException("Invalid bounded number.");
            if (number == 0 && text[begin..at].Split('e', 'E')[0].Any(c => c is >= '1' and <= '9'))
                throw new ArgumentException("Number underflows supported precision.");
            return number;
        }
    }
}
