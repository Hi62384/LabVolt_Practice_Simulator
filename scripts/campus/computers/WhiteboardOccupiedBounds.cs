using System;
using System.Collections.Generic;
using Godot;

/// <summary>Revision-cached geometric reservations for the shared physical board.</summary>
public partial class WhiteboardOccupiedBounds : RefCounted
{
    private readonly List<Rect2> regions = new();
    private int revision = -1, count;
    private Vector2 paperSize, inkSize;
    private bool coarse;
    private static readonly Rect2 Canvas = new(20, 20, 1560, 660);

    public void Reset()
    {
        regions.Clear(); revision = -1; count = 0; coarse = false;
        paperSize = Vector2.Zero; inkSize = Vector2.Zero;
    }

    public void Release() { Reset(); Dispose(); }

    public Godot.Collections.Array<Rect2> Reservations(Godot.Collections.Array paths, int nextRevision,
        Vector2 physicalSize, Vector2 writingSize, bool hasNotes)
    {
        bool append = nextRevision == revision + 1 && paths.Count > count && paperSize == physicalSize && inkSize == writingSize && !coarse;
        if (!append) { regions.Clear(); count = 0; coarse = false; }
        paperSize = physicalSize; inkSize = writingSize;
        if (paperSize.X <= 0 || paperSize.Y <= 0 || inkSize.X <= 0 || inkSize.Y <= 0) return new();
        for (int index = count; index < paths.Count; index++)
        {
            var path = paths[index];
            Variant source = path;
            float width = 5;
            if (path.VariantType == Variant.Type.Dictionary)
            {
                var data = path.AsGodotDictionary();
                if (!data.TryGetValue("points", out source)) continue;
                if (data.TryGetValue("width", out var value)) width = value.AsSingle();
            }
            Vector2[] points;
            if (source.VariantType == Variant.Type.PackedVector2Array) points = source.AsVector2Array();
            else if (source.VariantType == Variant.Type.Array)
            {
                var array = source.AsGodotArray(); points = new Vector2[array.Count];
                for (int i = 0; i < array.Count; i++) points[i] = array[i].AsVector2();
            }
            else continue;
            if (points.Length == 0) continue;
            var first = Pixel(points[0]);
            if (!first.IsFinite()) continue;
            var bounds = new Rect2(first, Vector2.Zero);
            foreach (var point in points) if (point.IsFinite()) bounds = bounds.Expand(Pixel(point));
            float textureHeight = Math.Max(1, MathF.Round(800 * paperSize.Y / paperSize.X));
            float halfWidthScale = Math.Max(paperSize.X / inkSize.X, 350 * paperSize.Y / (textureHeight * inkSize.Y));
            float padding = Math.Max(4, Math.Clamp(float.IsFinite(width) ? width : 5, 1, 24) * halfWidthScale + 3);
            Add(bounds.Grow(padding).Intersection(Canvas));
        }
        count = paths.Count; revision = nextRevision;
        var result = new Godot.Collections.Array<Rect2>();
        foreach (var region in regions) result.Add(region);
        if (hasNotes)
        {
            // This is the actual shared-paper notes panel in SchoolWorld._page.
            float textureHeight = Math.Max(1, MathF.Round(800 * paperSize.Y / paperSize.X));
            var a = Pixel(new Vector2(24f / 800, (textureHeight - 82) / textureHeight));
            var b = Pixel(new Vector2(776f / 800, (textureHeight - 12) / textureHeight));
            var panel = new Rect2(a, b - a).Intersection(Canvas);
            if (panel.HasArea()) result.Add(panel);
        }
        return result;
    }
    private Vector2 Pixel(Vector2 normalized) =>
        (normalized - Vector2.One * .5f) * paperSize / inkSize * new Vector2(1600, 700) + new Vector2(800, 350);
    private void Add(Rect2 bounds)
    {
        if (!bounds.HasArea()) return;
        for (int i = regions.Count - 1; i >= 0; i--)
        {
            if (!regions[i].Intersects(bounds, true)) continue;
            bounds = bounds.Merge(regions[i]); regions.RemoveAt(i); i = regions.Count;
        }
        regions.Add(bounds);
        if (regions.Count <= 256) return;
        // Dense independent marks are conservatively combined within horizontal
        // bands. Memory remains bounded without reserving the entire board.
        var bands = new Rect2[14]; var used = new bool[14];
        foreach (var region in regions)
        {
            int start = Math.Clamp((int)(region.Position.Y / 50), 0, 13);
            int end = Math.Clamp((int)(region.End.Y / 50), 0, 13);
            for (int row = start; row <= end; row++)
            {
                var part = region.Intersection(new Rect2(20, row * 50, 1560, 50));
                if (!part.HasArea()) continue;
                bands[row] = used[row] ? bands[row].Merge(part) : part; used[row] = true;
            }
        }
        regions.Clear(); for (int row = 0; row < 14; row++) if (used[row]) regions.Add(bands[row]);
        coarse = true;
    }
}
