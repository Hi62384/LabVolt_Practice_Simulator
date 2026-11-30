#nullable enable
using System;
using System.Collections.Generic;
using Godot;
using Ast = Godot.Collections.Dictionary;

public partial class CalculatorMath
{
    private Vector2 _contourYRange = new(-10, 10);
    private (int Row, float Left, float Right, Vector2 YRange, Ast Region)? _contourRegion;

    private readonly record struct ContourSegment(Vector3 Start, Vector3 End)
    {
        public double HeightAt(double x) =>
            Start.Y + (End.Y - (double)Start.Y) * (x - Start.X) / (End.X - (double)Start.X);
    }

    private Ast ImplicitGraphRegion(int row, Func<double, double, double> field, float left, float right)
    {
        if (_contourRegion is { } cached && cached.Row == row && cached.Left == left && cached.Right == right &&
            (cached.YRange == _contourYRange || cached.Region["total"].AsDouble() > 0))
            return cached.Region;

        var quads = new List<Vector3>();
        double area = 0, centerX = 0, centerY = 0;
        bool incomplete = false;
        if (right > left)
        {
            var xRange = new Vector2(left, right);
            var yRange = _contourYRange;
            Vector3[] contour = Array.Empty<Vector3>();
            for (int attempt = 0; attempt < 4; attempt++)
            {
                contour = SampleContour(field, xRange, yRange, 320, false);
                incomplete = false;
                for (int i = 0; i + 1 < contour.Length; i += 3)
                {
                    if (Math.Min(contour[i].X, contour[i + 1].X) >= right ||
                        Math.Max(contour[i].X, contour[i + 1].X) <= left) continue;
                    if (Math.Min(contour[i].Y, contour[i + 1].Y) < yRange.X ||
                        Math.Max(contour[i].Y, contour[i + 1].Y) > yRange.Y)
                    {
                        incomplete = true;
                        break;
                    }
                }
                if (!incomplete && contour.Length > 0) break;
                yRange += new Vector2(-1, 1) * (yRange.Y - yRange.X) * .75f;
            }

            if (!incomplete)
                AccumulateContourArea(contour, left, right, quads, out area, out centerX, out centerY);
        }
        var region = new Ast
        {
            ["between_branches"] = true,
            ["points"] = Variant.From(quads.ToArray()),
            ["total"] = incomplete ? double.NaN : area,
            ["center"] = area > 0 ? new Vector3((float)(centerX / area), (float)(centerY / area), 0)
                : new Vector3(left + (right - left) / 2, 0, 0)
        };
        _contourRegion = (row, left, right, _contourYRange, region);
        return region;
    }

    private static void AccumulateContourArea(Vector3[] contour, float left, float right, List<Vector3> quads,
        out double total, out double momentX, out double momentY)
    {
        var segments = new List<ContourSegment>();
        var cuts = new SortedSet<float> { left, right };
        for (int i = 0; i + 1 < contour.Length; i += 3)
        {
            Vector3 a = contour[i], b = contour[i + 1];
            if (a.X > b.X) (a, b) = (b, a);
            if (a.X == b.X || b.X <= left || a.X >= right) continue;
            segments.Add(new ContourSegment(a, b));
            cuts.Add(Math.Max(left, a.X));
            cuts.Add(Math.Min(right, b.X));
        }
        segments.Sort((a, b) => a.Start.X.CompareTo(b.Start.X));
        var active = new List<ContourSegment>();
        int next = 0;
        double previous = left;
        total = momentX = momentY = 0;
        foreach (double end in cuts)
        {
            if (end <= previous) continue;
            double mid = (previous + end) / 2;
            active.RemoveAll(segment => segment.End.X <= mid);
            while (next < segments.Count && segments[next].Start.X <= mid)
            {
                if (segments[next].End.X > mid) active.Add(segments[next]);
                next++;
            }
            active.Sort((a, b) => a.HeightAt(mid).CompareTo(b.HeightAt(mid)));
            // An odd crossing count does not define pairs of bounding branches.
            if (active.Count % 2 == 0)
            {
                for (int i = 0; i + 1 < active.Count; i += 2)
                {
                    var lower = active[i];
                    var upper = active[i + 1];
                    double lo0 = lower.HeightAt(previous), lo1 = lower.HeightAt(end);
                    double hi0 = upper.HeightAt(previous), hi1 = upper.HeightAt(end);
                    double area = (end - previous) * (hi0 - lo0 + hi1 - lo1) / 2;
                    if (area <= 0) continue;
                    total += area;
                    momentX += area * mid;
                    momentY += area * (lo0 + lo1 + hi0 + hi1) / 4;
                    quads.Add(new Vector3((float)previous, (float)lo0, 0));
                    quads.Add(new Vector3((float)end, (float)lo1, 0));
                    quads.Add(new Vector3((float)end, (float)hi1, 0));
                    quads.Add(new Vector3((float)previous, (float)hi0, 0));
                }
            }
            previous = end;
        }
    }
}
