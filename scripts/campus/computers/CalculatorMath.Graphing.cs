#nullable enable
using System;
using System.Collections.Generic;
using System.Linq;
using Godot;
using Complex = System.Numerics.Complex;
using Ast = Godot.Collections.Dictionary;

public partial class CalculatorMath
{
    private Func<double, double, double>?[] _implicitRows = Array.Empty<Func<double, double, double>?>();
    private Node?[] _graphRows = Array.Empty<Node?>();
    private Vector3[][] _graphSamples = Array.Empty<Vector3[]>();
    private int _graphKind;
    private Vector2[][] _projected = Array.Empty<Vector2[]>();
    private double _firstParameter;
    private double _parameterStep;

    public Godot.Collections.Array<string> SetGraphRows(Godot.Collections.Array trees, int kind)
    {
        _contourRegion = null;
        _graphKind = kind;
        _graphRows = new Node?[trees.Count];
        _implicitRows = new Func<double, double, double>?[trees.Count];
        _graphSamples = Array.Empty<Vector3[]>();
        _projected = Array.Empty<Vector2[]>();
        var definitions = new Dictionary<string, Node>();
        var errors = new Godot.Collections.Array<string>();
        string output = kind == 2 ? "z" : kind == 1 ? "r" : "y";
        for (int i = 0; i < trees.Count; i++)
        {
            string error = "";
            try
            {
                var tree = trees[i].AsGodotDictionary();
                if (tree.Count == 0) { errors.Add(""); continue; }
                Node node = Read(tree, 0);
                if (node.Operator == "=")
                {
                    if (node.Left is not { Operator: "atom" } &&
                        node.Right is { Operator: "atom", Text: var right } && right == output)
                        node = node with { Left = node.Right, Right = node.Left };
                    if (kind == 0 && (node.Left is not { Operator: "atom" } ||
                        node.Left.Text == "x" || IsContourConstant(node.Left.Text) ||
                        (node.Left.Text == "y" && node.Right!.Contains("y"))))
                    {
                        _graphRows[i] = node;
                        errors.Add("");
                        continue;
                    }
                    if (node.Left is not { Operator: "atom" } left)
                        throw new ArgumentException($"Use {output} = expression, or name = expression.");
                    if (left.Text != output)
                    {
                        if (left.Text is "x" or "y" or "z" or "θ" or "i" or "e" or "pi" or "tau" or "phi")
                            throw new ArgumentException("Choose a different variable name.");
                        definitions[left.Text] = node.Right!;
                        errors.Add("");
                        continue;
                    }
                    node = node.Right!;
                }
                _graphRows[i] = node;
            }
            catch (ArgumentException problem) { error = problem.Message; }
            errors.Add(error);
        }

        for (int i = 0; i < _graphRows.Length; i++)
        {
            if (_graphRows[i] is not Node row) continue;
            try
            {
                var resolved = ResolveGraphNames(row, definitions, new HashSet<string>(), 0, kind, new[] { 1024 });
                if (kind == 0 && resolved.Operator != "=" && resolved.Contains("y"))
                    resolved = new Node("=", "", new Node("atom", "y"), resolved);
                if (kind == 0 && resolved.Operator == "=")
                {
                    var residual = new Node("-", "", resolved.Left, resolved.Right);
                    _graphRows[i] = IsolateGraphY(residual) ?? resolved;
                    if (_graphRows[i]!.Operator == "=")
                        _implicitRows[i] = ContourField(resolved);
                }
                else _graphRows[i] = resolved;
            }
            catch (ArgumentException problem) { _graphRows[i] = null; errors[i] = problem.Message; }
        }
        return errors;
    }

    private static Node ResolveGraphNames(Node node, Dictionary<string, Node> definitions, HashSet<string> active,
        int depth, int kind, int[] budget)
    {
        if (depth > 48 || --budget[0] < 0) throw new ArgumentException("Graph expression is too deeply nested.");
        if (node.Operator != "atom")
            return node with {
                Left = node.Left == null ? null : ResolveGraphNames(node.Left, definitions, active, depth + 1, kind, budget),
                Right = node.Right == null ? null : ResolveGraphNames(node.Right, definitions, active, depth + 1, kind, budget)
            };
        if (kind == 1 && node.Text == "θ") return node with { Text = "x" };
        if (definitions.TryGetValue(node.Text, out Node? value))
        {
            if (!active.Add(node.Text)) throw new ArgumentException("Circular definition for " + node.Text + ".");
            var expanded = ResolveGraphNames(value, definitions, active, depth + 1, kind, budget);
            active.Remove(node.Text);
            return expanded;
        }
        if (node.Text.Length > 1 && node.Text.All(char.IsAsciiLetter) &&
            node.Text.All(c => c is 'x' or 'y' or 'i' || definitions.ContainsKey(c.ToString())))
        {
            var factors = node.Text.Select(c => ResolveGraphNames(new Node("atom", c.ToString()), definitions, active, depth + 1, kind, budget));
            return factors.Aggregate((left, right) => new Node("*", "", left, right));
        }
        if (!double.TryParse(node.Text, System.Globalization.NumberStyles.Float,
                System.Globalization.CultureInfo.InvariantCulture, out _) &&
            node.Text is not ("x" or "y" or "i" or "e" or "pi" or "π" or "tau" or "τ" or "phi" or "φ"))
            throw new ArgumentException("Unknown graph variable " + node.Text + ".");
        return node;
    }

    private static Node? IsolateGraphY(Node difference)
    {
        if (!TryTerms(difference, 1, out var terms) || terms.Keys.Select(power => power.Y).DefaultIfEmpty().Max() != 1)
            return null;
        var coefficient = Slice(terms, "y", 1);
        var remainder = Slice(terms, "y", 0);
        if (coefficient.Count == 1 && coefficient.TryGetValue(default, out var constant))
            return TermsNode(remainder.ToDictionary(term => term.Key, term => -term.Value / constant));
        // A coefficient that can vanish may create an entire vertical branch.
        return null;
    }

    public Ast GraphOperation(int row, string operation)
    {
        try
        {
            if (row < 0 || row >= _graphRows.Length || _graphRows[row] is not Node node)
                throw new ArgumentException("Select a graph equation.");
            if (_implicitRows[row] != null && operation is "differentiate" or "integrate")
                throw new ArgumentException("Isolate y to calculate a symbolic result for this curve.");
            Ast result = operation switch
            {
                "differentiate" => DifferentiateSymbolic(node, 1, "x"),
                "integrate" => IntegrateSymbolic(node, 1, "x"),
                _ => RunSymbolic(node, operation, _graphKind == 1, 1)
            };
            string output = _graphKind == 2 ? "z" : _graphKind == 1 ? "r" : "y";
            string expression = result["text"].AsString();
            if (_graphKind == 1)
                expression = System.Text.RegularExpressions.Regex.Replace(expression, @"\bx\b", "θ");
            return _implicitRows[row] != null
                ? Success(expression.Contains('=') ? expression : node.Display())
                : Success(output + " = " + expression);
        }
        catch (ArgumentException problem) { return new Ast { ["error"] = problem.Message }; }
    }

    public void SampleGraph(Vector2 xRange, Vector2 yRange, double limit)
    {
        _contourYRange = yRange;
        _graphSamples = new Vector3[_graphRows.Length][];
        _firstParameter = _graphKind == 1 ? 0 : xRange.X;
        _parameterStep = (_graphKind == 1 ? Math.Tau : xRange.Y - xRange.X) / 400;
        for (int row = 0; row < _graphRows.Length; row++)
        {
            Node? node = _graphRows[row];
            Vector3[] points = Array.Empty<Vector3>();
            if (node != null)
            {
                if (_graphKind == 2)
                    points = SurfaceLines(node, xRange, yRange, limit, 13, 24);
                else if (_implicitRows[row] is { } field)
                    points = SampleContour(field, xRange, yRange);
                else
                {
                    points = new Vector3[401];
                    for (int i = 0; i < points.Length; i++)
                    {
                        var point = GraphPoint(node, _firstParameter + i * _parameterStep);
                        points[i] = point.IsFinite() && Math.Abs(point.Y) < limit && Math.Abs(point.X) < limit ? point : Break();
                    }
                }
            }
            _graphSamples[row] = points;
        }
    }

    private static Vector3[] SurfaceLines(Node node, Vector2 xRange, Vector2 yRange, double limit, int rows, int divisions)
    {
        var points = new List<Vector3>(2 * rows * (divisions + 2));
        for (int axis = 0; axis < 2; axis++)
        {
            for (int row = 0; row < rows; row++)
            {
                for (int step = 0; step <= divisions; step++)
                {
                    float lane = (float)row / (rows - 1);
                    float travel = (float)step / divisions;
                    float x = Mathf.Lerp(xRange.X, xRange.Y, axis == 0 ? travel : lane);
                    float y = Mathf.Lerp(yRange.X, yRange.Y, axis == 0 ? lane : travel);
                    double z = PlotValue(node, x, y, 1);
                    points.Add(Math.Abs(z) < limit ? new Vector3(x, y, (float)z) : Break());
                }
                points.Add(Break());
            }
        }
        return points.ToArray();
    }

    private Vector3 GraphPoint(Node node, double parameter)
    {
        try
        {
            if (_graphKind == 1)
            {
                // Real output is a signed radius. Complex output adds a phase offset.
                Complex radius = node.Evaluate(parameter, 0, 1, true);
                Complex point = radius * Complex.FromPolarCoordinates(1, parameter);
                return new Vector3((float)point.Real, (float)point.Imaginary, (float)parameter);
            }
            return new Vector3((float)parameter, (float)PlotValue(node, parameter, 0, 1), 0);
        }
        catch (ArgumentException) { }
        return Break();
    }

    public Godot.Collections.Array ProjectGraph(Vector2 center, float scale, Basis camera, Vector3 target, float distance)
    {
        _graphScreenOrigin = center;
        _graphScreenScale = scale;
        var result = new Godot.Collections.Array();
        _projected = new Vector2[_graphSamples.Length][];
        Basis view = camera.Transposed();
        for (int row = 0; row < _projected.Length; row++)
        {
            var curve = _graphSamples[row];
            var screen = new Vector2[curve.Length];
            for (int i = 0; i < curve.Length; i++)
            {
                Vector3 point = curve[i];
                if (!point.IsFinite()) screen[i] = Vector2.Inf;
                else if (_graphKind != 2) screen[i] = center + new Vector2(point.X, -point.Y) * scale;
                else
                {
                    Vector3 local = view * (point - target);
                    float depth = distance - local.Z;
                    screen[i] = depth < .1f ? Vector2.Inf : center + new Vector2(local.X, -local.Y) * (scale * 22 / depth);
                }
            }
            _projected[row] = screen;
            result.Add(Variant.From(screen));
        }
        return result;
    }

    public Ast HitGraph(Vector2 mouse, float maxGap)
    {
        int row = -1, index = 0;
        float fraction = 0, nearest = 64;
        for (int r = 0; r < _projected.Length; r++)
        {
            var curve = _projected[r];
            for (int i = 0; i < curve.Length - 1; i++)
            {
                Vector2 a = curve[i], b = curve[i + 1];
                if (!a.IsFinite() || !b.IsFinite() || a.DistanceSquaredTo(b) > maxGap * maxGap) continue;
                Vector2 line = b - a;
                float t = line.LengthSquared() > 0 ? Math.Clamp((mouse - a).Dot(line) / line.LengthSquared(), 0, 1) : 0;
                float distance = mouse.DistanceSquaredTo(a + line * t);
                if (distance > nearest) continue;
                nearest = distance;
                row = r;
                index = i;
                fraction = t;
            }
        }
        if (row < 0 || _graphRows[row] is not Node node) return new Ast();

        Vector3 point;
        string feature = "";
        if (_graphKind == 2)
        {
            point = _graphSamples[row][index].Lerp(_graphSamples[row][index + 1], fraction);
            point.Z = (float)PlotValue(node, point.X, point.Y, 1);
        }
        else if (_implicitRows[row] is { } field)
        {
            point = RefineContourHit(field, _graphSamples[row][index].Lerp(_graphSamples[row][index + 1], fraction));
        }
        else
        {
            point = RefineGraphHit(row, index, fraction, 0, 0);
            var curve = _graphSamples[row];
            var screen = _projected[row];
            float snap = 100;
            for (int i = Math.Max(0, index - 16); i < Math.Min(curve.Length - 1, index + 17); i++)
            {
                Vector2 at = screen[i], next = screen[i + 1];
                if (!at.IsFinite() || !next.IsFinite() || at.DistanceSquaredTo(next) > maxGap * maxGap) continue;
                float distance = mouse.DistanceSquaredTo((at + next) / 2);
                if (distance < snap && _graphKind == 0)
                {
                    if (Crosses(curve[i].Y, curve[i + 1].Y))
                    {
                        snap = distance;
                        point = RefineGraphHit(row, i, 0, 0, 2);
                        feature = "x-intercept";
                    }
                    for (int r = 0; r < _graphSamples.Length; r++)
                    {
                        var other = _graphSamples[r];
                        if (r == row || _implicitRows[r] != null || other.Length <= i + 1 || !other[i].IsFinite() || !other[i + 1].IsFinite()) continue;
                        if (!Crosses(curve[i].Y - other[i].Y, curve[i + 1].Y - other[i + 1].Y)) continue;
                        snap = distance;
                        point = RefineGraphHit(row, i, 0, r, 1);
                        feature = "Intersection";
                        break;
                    }
                }
                if (i == 0 || !curve[i - 1].IsFinite()) continue;
                float Value(Vector3 p) => _graphKind == 1 ? p.X * p.X + p.Y * p.Y : p.Y;
                float a = Value(curve[i - 1]), b = Value(curve[i]), c = Value(curve[i + 1]);
                float tolerance = 1e-6f * Math.Max(Math.Abs(b), 1e-5f);
                bool minimum = b <= a && b <= c && Math.Max(a, c) - b > tolerance;
                bool maximum = b >= a && b >= c && b - Math.Min(a, c) > tolerance;
                distance = mouse.DistanceSquaredTo(at);
                if (distance >= snap || (!minimum && !maximum)) continue;
                double low = _firstParameter + (i - 1) * _parameterStep, high = low + 2 * _parameterStep;
                for (int iteration = 0; iteration < 16; iteration++)
                {
                    double left = (2 * low + high) / 3, right = (low + 2 * high) / 3;
                    if ((Value(GraphPoint(node, left)) < Value(GraphPoint(node, right))) == minimum)
                        high = right;
                    else low = left;
                }
                snap = distance;
                point = GraphPoint(node, (low + high) / 2);
                feature = minimum ? "Local minimum" : "Local maximum";
            }
            if (_graphKind == 1 && SnapPolarIntersection(row, index, mouse, maxGap, ref snap, out var crossing))
            {
                point = crossing;
                feature = "Intersection";
            }
        }
        if (_graphKind == 0 && point.IsFinite())
            SnapContourFeatures(row, mouse, ref point, ref feature);
        return point.IsFinite() ? new Ast { ["point"] = point, ["slope"] = GraphSlope(row, point), ["feature"] = feature } : new Ast();
    }

    private bool SnapPolarIntersection(int row, int index, Vector2 mouse, float maxGap,
        ref float nearest, out Vector3 point)
    {
        point = Break();
        var curve = _projected[row];
        var node = _graphRows[row]!;
        for (int i = Math.Max(0, index - 4); i < Math.Min(curve.Length - 1, index + 5); i++)
        {
            Vector2 a = curve[i], b = curve[i + 1];
            if (!a.IsFinite() || !b.IsFinite() || a.DistanceSquaredTo(b) > maxGap * maxGap) continue;
            Vector2 direction = b - a;
            for (int r = 0; r < _projected.Length; r++)
            {
                if (r == row) continue;
                var other = _projected[r];
                for (int j = 0; j < other.Length - 1; j++)
                {
                    Vector2 c = other[j], d = other[j + 1];
                    if (!c.IsFinite() || !d.IsFinite() || c.DistanceSquaredTo(d) > maxGap * maxGap) continue;
                    Vector2 segment = d - c;
                    float determinant = direction.Cross(segment);
                    if (Math.Abs(determinant) < 1e-6) continue;
                    float t = (c - a).Cross(segment) / determinant;
                    float u = (c - a).Cross(direction) / determinant;
                    if (t < 0 || t > 1 || u < 0 || u > 1) continue;
                    float distance = mouse.DistanceSquaredTo(a + direction * t);
                    if (distance >= nearest) continue;
                    nearest = distance;
                    point = GraphPoint(node, (i + t) * _parameterStep);
                }
            }
        }
        return point.IsFinite();
    }

    private static bool Crosses(float a, float b) => a != b && ((a <= 0 && b >= 0) || (a >= 0 && b <= 0));

    private Vector3 RefineGraphHit(int row, int index, float fraction, int otherRow, int feature)
    {
        if (_graphRows[row] is not Node node || _graphKind == 2) return _graphSamples[row][index];
        double low = _firstParameter + index * _parameterStep;
        double high = low + _parameterStep;
        if (feature != 0 && _graphKind == 0)
        {
            double Difference(double x)
            {
                var point = GraphPoint(node, x);
                return feature == 1 && _graphRows[otherRow] is Node other
                    ? point.Y - GraphPoint(other, x).Y : point.Y;
            }
            double start = Difference(low);
            for (int i = 0; i < 15; i++)
            {
                double mid = (low + high) / 2;
                if ((start < 0) == (Difference(mid) < 0)) low = mid;
                else high = mid;
            }
            return GraphPoint(node, (low + high) / 2);
        }
        return GraphPoint(node, low + _parameterStep * fraction);
    }

    public Vector3 GraphSlope(int row, Vector3 point)
    {
        if (_graphRows[row] is not Node node) return Break();
        if (_implicitRows[row] is { } field)
        {
            var gradient = ContourGradient(field, point.X, point.Y);
            float slope = Math.Abs(gradient.Y) <= 1e-6f * Math.Abs(gradient.X) ? float.NaN : -gradient.X / gradient.Y;
            return new Vector3(slope, 0, 0);
        }
        const double step = .0005;
        if (_graphKind == 2)
        {
            double dx = (PlotValue(node, point.X + step, point.Y, 1) - PlotValue(node, point.X - step, point.Y, 1)) / (2 * step);
            double dy = (PlotValue(node, point.X, point.Y + step, 1) - PlotValue(node, point.X, point.Y - step, 1)) / (2 * step);
            return new Vector3((float)dx, (float)dy, 0);
        }
        double parameter = _graphKind == 1 ? point.Z : point.X;
        Vector3 before = GraphPoint(node, parameter - step);
        Vector3 after = GraphPoint(node, parameter + step);
        return new Vector3((after.Y - before.Y) / (after.X - before.X), 0, 0);
    }

    public Ast GraphRegion(int row, Vector2 a, Vector2 b)
    {
        if (_graphKind == 2 || row < 0 || row >= _graphRows.Length || _graphRows[row] is not Node node) return new Ast();
        if (_implicitRows[row] is { } field)
            return ImplicitGraphRegion(row, field, Math.Min(a.X, b.X), Math.Max(a.X, b.X));
        _contourRegion = null;
        var points = new List<Vector3>();
        double total = 0;
        const int samples = 128;
        double first = Math.Min(a.X, b.X);
        double step = Math.Abs(a.X - b.X) / samples;
        for (int i = 0; i <= samples; i++)
        {
            var point = GraphPoint(node, first + i * step);
            points.Add(point);
            double value = _graphKind == 1 ? ((double)point.X * point.X + (double)point.Y * point.Y) / 2 : Math.Abs(point.Y);
            total += (i == 0 || i == samples ? 1 : i % 2 == 0 ? 2 : 4) * value;
        }
        total *= step / 3;
        return new Ast { ["points"] = Variant.From(points.ToArray()), ["total"] = total };
    }
}
