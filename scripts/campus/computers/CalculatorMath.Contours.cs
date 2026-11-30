#nullable enable
using System;
using System.Collections.Generic;
using System.Linq;
using Godot;

public partial class CalculatorMath
{
    private float _graphScreenScale;
    private Vector2 _graphScreenOrigin;

    private static Func<double, double, double> ContourField(Node relation)
    {
        Node left = relation.Left!, right = relation.Right!;
        Node residual = IsZero(left) ? ZeroSet(right) : IsZero(right) ? ZeroSet(left) : new Node("-", "", left, right);
        // Precompute coefficients once per equation edit. Most conics and other
        // polynomial contours can then be sampled without complex arithmetic.
        if (!TryTerms(residual, 1, out var terms) || terms.Keys.Any(power => power.Z != 0) ||
            terms.Values.Any(value => Math.Abs(value.Imaginary) > Epsilon))
            return (x, y) => PlotValue(residual, x, y, 1);
        int width = terms.Keys.Select(power => power.X).DefaultIfEmpty().Max() + 1;
        int height = terms.Keys.Select(power => power.Y).DefaultIfEmpty().Max() + 1;
        var coefficients = new double[height, width];
        foreach (var term in terms)
            coefficients[term.Key.Y, term.Key.X] = term.Value.Real;
        return (x, y) =>
        {
            double value = 0;
            for (int j = height - 1; j >= 0; j--)
            {
                double strip = 0;
                for (int i = width - 1; i >= 0; i--)
                    strip = strip * x + coefficients[j, i];
                value = value * y + strip;
            }
            return value;
        };
    }

    private static bool IsContourConstant(string text) =>
        text is "i" or "e" or "pi" or "π" or "tau" or "τ" or "phi" or "φ" ||
        double.TryParse(text, System.Globalization.NumberStyles.Float,
            System.Globalization.CultureInfo.InvariantCulture, out _);

    private static bool IsZero(Node node) =>
        node.Operator == "atom" && double.TryParse(node.Text, System.Globalization.NumberStyles.Float,
            System.Globalization.CultureInfo.InvariantCulture, out double value) && value == 0;

    private static Node ZeroSet(Node node)
    {
        // Positive integral powers and absolute values have the same zeros
        // as their operands, even where the original field only touches zero.
        var factors = new HashSet<Node>();
        void Collect(Node factor)
        {
            if (factor.Operator == "*")
            {
                Collect(factor.Left!);
                Collect(factor.Right!);
            }
            else if (factor is { Operator: "function", Text: "abs" } ||
                (factor is { Operator: "^", Right: { Operator: "atom" } power } &&
                 int.TryParse(power.Text, out int exponent) && exponent > 0))
                Collect(factor.Left!);
            else factors.Add(factor);
        }
        Collect(node);
        return factors.Aggregate((a, b) => new Node("*", "", a, b));
    }

    private static Vector3[] SampleContour(Func<double, double, double> field, Vector2 xRange, Vector2 yRange,
        int divisions = 144, bool squareCells = true)
    {
        // Keep plot cells roughly square. For integration, resolve the selected x strip
        // independently of its height so narrow intervals still sample both branches well.
        double dx = (xRange.Y - xRange.X) / divisions, dy = (yRange.Y - yRange.X) / divisions;
        if (squareCells) dx = dy = Math.Max(dx, dy);
        if (!(dx > 0) || !(dy > 0) || !double.IsFinite(dx + dy)) return Array.Empty<Vector3>();
        int columns = (int)Math.Ceiling((xRange.Y - xRange.X) / dx) + 3;
        int rows = (int)Math.Ceiling((yRange.Y - yRange.X) / dy) + 3;
        double startX = xRange.X - dx, startY = yRange.X - dy;
        var values = new double[rows, columns];
        for (int y = 0; y < rows; y++)
            for (int x = 0; x < columns; x++)
                values[y, x] = field(startX + x * dx, startY + y * dy);

        var points = new List<Vector3>();
        Span<double> corners = stackalloc double[4];
        Span<int> edges = stackalloc int[4];
        Span<Vector2> positions = stackalloc Vector2[4];
        for (int y = 0; y < rows - 1; y++)
        {
            for (int x = 0; x < columns - 1; x++)
            {
                corners[0] = values[y, x];
                corners[1] = values[y, x + 1];
                corners[2] = values[y + 1, x + 1];
                corners[3] = values[y + 1, x];
                int crossings = 0;
                bool finite = true;
                for (int edge = 0; edge < 4; edge++)
                {
                    double a = corners[edge], b = corners[(edge + 1) % 4];
                    finite &= double.IsFinite(a);
                    if ((a >= 0) != (b >= 0)) edges[crossings++] = edge;
                }
                if (!finite || crossings == 0) continue;

                double x0 = startX + x * dx, y0 = startY + y * dy;
                for (int i = 0; i < crossings; i++)
                {
                    int edge = edges[i];
                    double xA = x0 + (edge is 1 or 2 ? dx : 0);
                    double yA = y0 + (edge >= 2 ? dy : 0);
                    double edgeX = edge == 0 ? dx : edge == 2 ? -dx : 0;
                    double edgeY = edge == 1 ? dy : edge == 3 ? -dy : 0;
                    positions[i] = ContourEdge(field, xA, yA, edgeX, edgeY, corners[edge], corners[(edge + 1) % 4]);
                }
                if (crossings == 2)
                    AppendContourSegment(points, positions[0], positions[1]);
                else
                {
                    double center = field(x0 + dx / 2, y0 + dy / 2);
                    if (!double.IsFinite(center)) continue;
                    if ((center >= 0) == (corners[0] >= 0))
                    {
                        AppendContourSegment(points, positions[0], positions[1]);
                        AppendContourSegment(points, positions[2], positions[3]);
                    }
                    else
                    {
                        AppendContourSegment(points, positions[0], positions[3]);
                        AppendContourSegment(points, positions[1], positions[2]);
                    }
                }
            }
        }
        return points.ToArray();
    }

    private static Vector2 ContourEdge(Func<double, double, double> field,
        double x, double y, double dx, double dy, double a, double b)
    {
        if (a == 0) return new Vector2((float)x, (float)y);
        if (b == 0) return new Vector2((float)(x + dx), (float)(y + dy));
        double low = 0, high = 1;
        double tolerance = Math.Max(Math.Abs(a), Math.Abs(b)) * 1e-5;
        double t = .5;
        for (int i = 0; i < 18; i++)
        {
            t = (low + high) / 2;
            double value = field(x + t * dx, y + t * dy);
            if (!double.IsFinite(value)) break;
            if (Math.Abs(value) <= tolerance)
                return new Vector2((float)(x + t * dx), (float)(y + t * dy));
            if ((value >= 0) == (a >= 0)) low = t;
            else high = t;
        }
        // A sign change across a pole does not establish a root.
        return Vector2.Inf;
    }

    private static void AppendContourSegment(List<Vector3> points, Vector2 a, Vector2 b)
    {
        if (!a.IsFinite() || !b.IsFinite() || a == b) return;
        points.Add(new Vector3(a.X, a.Y, 0));
        points.Add(new Vector3(b.X, b.Y, 0));
        points.Add(Break());
    }

    private static Vector2 ContourGradient(Func<double, double, double> field, double x, double y)
    {
        double dx = 1e-5 * Math.Max(1, Math.Abs(x));
        double dy = 1e-5 * Math.Max(1, Math.Abs(y));
        return new Vector2((float)((field(x + dx, y) - field(x - dx, y)) / (2 * dx)),
            (float)((field(x, y + dy) - field(x, y - dy)) / (2 * dy)));
    }

    private Vector3 RefineContourHit(Func<double, double, double> field, Vector3 estimate)
    {
        var origin = new Vector2(estimate.X, estimate.Y);
        var point = origin;
        for (int i = 0; i < 4; i++)
        {
            var gradient = ContourGradient(field, point.X, point.Y);
            double value = field(point.X, point.Y);
            if (!gradient.IsFinite() || gradient.LengthSquared() == 0 || !double.IsFinite(value)) break;
            Vector2 next = point - gradient * (float)(value / gradient.LengthSquared());
            if (!next.IsFinite() || origin.DistanceTo(next) * _graphScreenScale > 4) break;
            point = next;
        }
        return new Vector3(point.X, point.Y, 0);
    }

    private void SnapContourFeatures(int row, Vector2 mouse, ref Vector3 point, ref string feature)
    {
        var field = _implicitRows[row];
        if (field == null && !_implicitRows.Any(other => other != null)) return;

        var origin = new Vector2(point.X, point.Y);
        Vector2 screenOrigin = _graphScreenOrigin;
        float nearest = string.IsNullOrEmpty(feature) ? 100 : mouse.DistanceSquaredTo(Screen(origin));
        Vector2 best = origin;
        string label = feature;
        Vector2 Screen(Vector2 at) => screenOrigin + new Vector2(at.X, -at.Y) * _graphScreenScale;
        void Candidate(Func<double, double, double> first, Func<double, double, double> second,
            string name, bool extremum = false)
        {
            if (!SolveContourIntersection(first, second, origin, 14 / _graphScreenScale, out var at))
                return;
            float distance = mouse.DistanceSquaredTo(Screen(at));
            if (distance >= nearest - .001f) return;
            if (extremum)
            {
                var gradient = ContourGradient(first, at.X, at.Y);
                double step = .25 / _graphScreenScale;
                double curvature = (second(at.X + step, at.Y) - second(at.X - step, at.Y)) / (2 * step);
                if (gradient.Y == 0 || curvature == 0) return;
                name = -curvature / gradient.Y > 0 ? "Local minimum" : "Local maximum";
            }
            nearest = distance;
            best = at;
            label = name;
        }

        if (field != null)
        {
            Candidate(field, (_, y) => y, "x-intercept");
            Candidate(field, (x, y) => ContourGradient(field, x, y).X, "", true);
            Candidate(field, (x, _) => x, "y-intercept");
            Candidate(field, (x, y) => ContourGradient(field, x, y).Y, "Vertical tangent");
        }
        for (int other = 0; other < _graphRows.Length; other++)
        {
            if (other == row || _graphRows[other] is not Node otherNode) continue;
            var otherField = _implicitRows[other];
            if (field == null && otherField == null) continue;
            var currentNode = _graphRows[row]!;
            Candidate(field ?? ((x, y) => PlotValue(currentNode, x, 0, 1) - y),
                otherField ?? ((x, y) => PlotValue(otherNode, x, 0, 1) - y), "Intersection");
        }
        point = new Vector3(best.X, best.Y, 0);
        feature = label;
    }

    private static bool SolveContourIntersection(Func<double, double, double> first,
        Func<double, double, double> second, Vector2 origin, float radius, out Vector2 point)
    {
        point = origin;
        for (int i = 0; i < 9; i++)
        {
            double firstValue = first(point.X, point.Y), secondValue = second(point.X, point.Y);
            var a = ContourGradient(first, point.X, point.Y);
            var b = ContourGradient(second, point.X, point.Y);
            double determinant = a.Cross(b);
            if (!double.IsFinite(determinant) || Math.Abs(determinant) <= 1e-7 * a.Length() * b.Length())
                return false;
            var correction = new Vector2((float)((firstValue * b.Y - secondValue * a.Y) / determinant),
                (float)((secondValue * a.X - firstValue * b.X) / determinant));
            if (!correction.IsFinite()) return false;
            if (correction.Length() <= radius * 1e-4f) return true;
            point -= correction;
            if (point.DistanceTo(origin) > radius) return false;
        }
        return false;
    }
}
