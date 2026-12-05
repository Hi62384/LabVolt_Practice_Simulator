using Godot;
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using NVector2=System.Numerics.Vector2;
using NMatrix=System.Numerics.Matrix3x2;

namespace CollegeSimulator.UniversalAnimation;

// Independent logical 1280 x 720 drawing surface. Every curve and marker uses
// AnimationRuntime.GraphLocal/GraphPoint and the same hierarchy transform.
public partial class UniversalAnimationCanvas : Control
{
    public const float LogicalWidth=1280,LogicalHeight=720;
    public AnimationRuntime? Runtime {get;private set;}
    public readonly List<string> DrawDiagnostics=new();
    private static readonly Color Ink=new("#e4edf6"), Grid=new("#34455b"), Panel=new("#142334"), Axis=new("#8295aa");
    private static Vector2 V(NVector2 v)=>new(v.X,v.Y);
    public void Present(AnimationRuntime? runtime){Runtime=runtime;QueueRedraw();}
    public Transform2D CanvasTransform()
    {
        float scale=Math.Max(.001f,Math.Min(Size.X/LogicalWidth,Size.Y/LogicalHeight));
        return new Transform2D(0,new Vector2(scale,scale),0,(Size-new Vector2(LogicalWidth,LogicalHeight)*scale)/2);
    }
    public Vector2 ToView(NVector2 world)=>CanvasTransform()*V(world);
    public Vector2 ToView(string id,NVector2 world)=>CanvasTransform()*V(Runtime!.Project2(id,world));
    public override void _Draw()
    {
        DrawDiagnostics.Clear();
        if(Runtime==null)return;
        var r=Runtime;r.BeginCanvasDraw();var baseStage=CanvasTransform();var camera=r.Camera2();
        var ordered=r.Program.Objects.Values.Where(o=>AnimationSchema.Kinds[o.Kind].Space=="2d")
            .OrderBy(o=>EffectiveLayer(r,o)).ThenBy(o=>o.Line);
        foreach(var o in ordered)
        {
            if(!r.Visibility(o.Id).Visible||r.Visibility(o.Id).Alpha<=.001)continue;
            try
            {
                if(o.Kind=="camera2")continue;
                var stage=r.ScreenSpace(o.Id)?baseStage:baseStage*Convert(camera);
                NMatrix m=r.World2(o.Id);
                if(!Valid(m))throw new ArithmeticException("Hierarchy transform exceeds render budget");
                DrawSetTransformMatrix(stage*Convert(m));
                DrawObject(r,o,stage);
            }
            catch(Exception ex) when(ex is ArithmeticException or ArgumentException or InvalidOperationException)
            {if(DrawDiagnostics.Count<64)DrawDiagnostics.Add(o.Id+": "+ex.Message);}
        }
        DrawSetTransformMatrix(Transform2D.Identity);
    }
    private static bool Valid(NMatrix m)=>new[]{m.M11,m.M12,m.M21,m.M22,m.M31,m.M32}.All(v=>float.IsFinite(v)&&Math.Abs(v)<=1e6);
    private static Transform2D Convert(NMatrix m)=>new(new Vector2(m.M11,m.M12),new Vector2(m.M21,m.M22),new Vector2(m.M31,m.M32));
    private static double EffectiveLayer(AnimationRuntime r,AnimationObject o)
    {
        double layer=r.Property(o.Id,"layer");
        // A graph background can never obscure its own marker, even when the
        // user moves the graph to a higher rendering layer.
        return o.Kind is "marker" or "tangent"?Math.Max(layer,r.Property(o.Text["graph"],"layer")+(o.Kind=="marker"?.002:.001)):layer;
    }
    private static Color Pen(AnimationRuntime r,string id)=>new((float)r.Property(id,"red"),(float)r.Property(id,"green"),(float)r.Property(id,"blue"),(float)r.Visibility(id).Alpha);
    private void DrawObject(AnimationRuntime r,AnimationObject o,Transform2D stage)
    {
        string id=o.Id;float P(string k)=>(float)r.Property(id,k);
        var pen=Pen(r,id);float progress=P("progress");
        switch(o.Kind)
        {
            case "group":case "anchor":case "projected":case "term":return;
            case "inset":
                DrawRect(new Rect2(-P("width")/2,-P("height")/2,P("width"),P("height")),pen,false,P("stroke"),true);return;
            case "route_value":
                var result=r.NetworkRoute(o.Text["target"]);string measurement=result==null?"unreachable":(o.Text["metric"] switch{"distance"=>result.Distance,"hops"=>result.Edges.Length,_=>result.Weight}).ToString("F"+(int)P("digits"),CultureInfo.InvariantCulture);
                Label(o.Text["text"]+" "+measurement,Vector2.Zero,(int)P("font"),P("width"),pen);return;
            case "equation":DrawEquation(r,o,stage,pen);return;
            case "circle":DrawCircle(Vector2.Zero,P("radius"),pen,P("filled")>.5,P("stroke"),true);return;
            case "rect":
                DrawRect(new Rect2(new Vector2(-P("width"),-P("height"))/2,new Vector2(P("width"),P("height"))),pen,P("filled")>.5,P("stroke"),true);return;
            case "ellipse":
                var ellipse=Enumerable.Range(0,97).Select(i=>new Vector2(MathF.Cos(i*MathF.Tau/96)*P("width")/2,MathF.Sin(i*MathF.Tau/96)*P("height")/2)).ToArray();
                if(P("filled")>.5&&progress>=.999f)DrawColoredPolygon(ellipse[..^1],pen);else Trace(ellipse,pen,P("stroke"),progress,false);return;
            case "arc":
                float a=Mathf.DegToRad(P("angle_start")),b=Mathf.DegToRad(P("angle_end"));
                if(progress>0&&Math.Abs(b-a)>.0001f)
                {
                    var arc=Enumerable.Range(0,97).Select(i=>Vector2.FromAngle(a+(b-a)*i/96)*P("radius")).ToArray();
                    Trace(arc,pen,P("stroke"),progress,false);
                }return;
            case "regular":
                Polygon(ProceduralGeometry.Regular((int)P("sides"),P("radius")).Select(V).ToArray(),pen,P("stroke"),progress,P("filled")>.5);return;
            case "polygon":
                Polygon(r.Path(id).Select(V).ToArray(),pen,P("stroke"),progress,P("filled")>.5);return;
            case "line":case "arrow":case "path":case "bezier":
                Trace(r.Path(id).Select(V).ToArray(),pen,P("stroke"),progress,o.Kind=="arrow");return;
            case "curve":
                DrawCurve(r,o,pen,progress);return;
            case "cloud":
                int particles=(int)P("count");if(!r.ReserveVisualSamples(id,particles))return;
                for(int i=0;i<particles;i++)
                {
                    var sample=r.EvaluateParametric(id,(double)i/Math.Max(1,particles-1),index:i);
                    if(sample==null||sample[2]<=0||sample[3]<=0)continue;
                    float radius=Math.Clamp((float)sample[2]*P("radius"),.1f,100);
                    DrawCircle(new Vector2((float)sample[0],(float)sample[1]),radius,new Color(pen.R,pen.G,pen.B,pen.A*Math.Clamp((float)sample[3],0,1)),true,-1,true);
                }return;
            case "field":
                int rows=(int)P("rows"),columns=(int)P("columns");if(!r.ReserveVisualSamples(id,rows*columns))return;
                for(int row=0;row<rows;row++)for(int col=0;col<columns;col++)
                {
                    double u=2.0*col/(columns-1)-1,v=2.0*row/(rows-1)-1;
                    var sample=r.EvaluateParametric(id,u,v);if(sample==null)continue;
                    Vector2 direction=new((float)sample[0],(float)sample[1]);
                    float length=direction.Length()*P("gain");
                    if(length<.01f)continue;
                    Vector2 origin=new((float)u*P("width")/2,(float)v*P("height")/2);
                    direction=direction.Normalized()*Math.Min(length,P("max_length"));
                    Trace(new[]{origin,origin+direction},pen,P("stroke"),progress,true);
                }return;
            case "particles":
                int count=(int)P("count");if(!r.ReserveVisualSamples(id,count))return;
                for(int i=0;i<count;i++)DrawCircle(V(r.Particle(id,i)),P("radius"),pen,true,-1,true);
                return;
            case "label":
                Label(o.Text["text"],Vector2.Zero,(int)P("font"),P("width"),pen,progress);return;
            case "value":
                string formatted=P("value").ToString("F"+(int)P("digits"),CultureInfo.InvariantCulture);
                Label((o.Text["text"]+" "+formatted+" "+o.Text["unit"]).Trim(),Vector2.Zero,(int)P("font"),1100,pen,progress);return;
            case "graph":DrawGraph(r,o,pen,progress);return;
            case "tangent":
                string graph=o.Text["graph"];
                var segment=r.TangentLocal(id);
                if(segment.HasValue&&Valid(r.World2(graph)))
                {
                    var bounds=r.GraphBounds(graph);var tangentStart=V(segment.Value.A);var tangentEnd=V(segment.Value.B);
                    var rect=new Rect2(-(float)bounds.Width/2,-(float)bounds.Height/2,(float)bounds.Width,(float)bounds.Height);
                    if(Clip(rect,ref tangentStart,ref tangentEnd))
                    {
                        DrawSetTransformMatrix(stage*Convert(r.World2(graph)));
                        Trace(new[]{tangentStart,tangentEnd},pen,P("stroke"),progress,false);
                    }
                }return;
            case "marker":
                var point=r.MarkerWorld(id);
                if(point.HasValue)
                {
                    DrawSetTransformMatrix(stage);
                    Vector2 center=V(point.Value);
                    DrawCircle(center,P("radius")+2,new Color("#081322"),true,-1,true);
                    DrawCircle(center,P("radius"),pen,true,-1,true);
                }return;
            case "connection":
                string from=o.Text["from"],to=o.Text["to"];
                if(!r.Visibility(from).Visible||!r.Visibility(to).Visible)return;
                if(r.ScreenSpace(from)!=r.ScreenSpace(to))throw new ArgumentException("Connection endpoints use different coordinate spaces");
                if(!Valid(r.World2(from))||!Valid(r.World2(to)))return;
                DrawSetTransformMatrix(stage);
                var wirePath=r.ConnectionPath(id);
                Trace(wirePath.Select(V).ToArray(),pen,P("stroke"),progress,P("directed")>.5);
                int flowCount=(int)P("count");
                if(flowCount>0&&r.ReserveVisualSamples(id,flowCount))
                {
                    for(int i=0;i<flowCount;i++)
                    {
                        double phase=(double)i/flowCount+P("flow_phase")+r.Time*P("flow");
                        DrawCircle(V(AnimationRuntime.PointAlong(wirePath,phase)),P("radius"),pen,true,-1,true);
                    }
                }return;
            case "route":
                var route=r.NetworkRoute(id);if(route==null)return;
                DrawSetTransformMatrix(stage);
                foreach(var edge in route.Edges)
                {
                    var routePoints=r.ConnectionPath(edge.Id).Select(V).ToArray();
                    if(edge.Reversed)Array.Reverse(routePoints);
                    Trace(routePoints,pen,P("stroke"),progress,false);
                }return;
        }
    }
    private void DrawCurve(AnimationRuntime r,AnimationObject o,Color ink,float progress)
    {
        var points=r.CurveSamples(o.Id);var valid=new List<Vector2>();
        float stroke=(float)r.Property(o.Id,"stroke");
        if(points.All(p=>p.HasValue))
        {
            var path=points.Select(p=>V(p!.Value)).ToArray();
            if(r.Property(o.Id,"closed")>.5){if(path.Length>3&&path[0].DistanceSquaredTo(path[^1])<1e-8f)path=path[..^1];Polygon(path,ink,stroke,progress,r.Property(o.Id,"filled")>.5);}
            else Trace(path,ink,stroke,progress,false);
            return;
        }
        int end=Math.Min(points.Length,(int)Math.Ceiling(points.Length*progress));
        for(int i=0;i<end;i++)
        {
            if(points[i].HasValue)valid.Add(V(points[i]!.Value));
            else{Trace(valid.ToArray(),ink,stroke,1,false);valid.Clear();}
        }
        Trace(valid.ToArray(),ink,stroke,1,false);
    }
    private void DrawEquation(AnimationRuntime r,AnimationObject eq,Transform2D stage,Color ink)
    {
        if(!r.Program.Equations.TryGetValue(eq.Id,out var root))return;
        var font=ThemeDB.FallbackFont;
        string Text(string id)
        {
            var term=r.Program.Objects[id];
            if(term.Text["format"]=="number")
                return r.Property(id,"value").ToString("F"+(int)r.Property(id,"digits"),CultureInfo.InvariantCulture)+term.Text["unit"];
            return term.Text["text"];
        }
        var layout=EquationLayout.Build(root,(int)r.Property(eq.Id,"font"),(id,size)=>
        {
            var dim=font.GetStringSize(Text(id),HorizontalAlignment.Left,-1,size);
            return new NVector2(Math.Max(dim.X,1),Math.Max(dim.Y,1));
        });
        Transform2D basis=stage*Convert(r.World2(eq.Id));
        DrawSetTransformMatrix(basis);
        foreach(var stroke in layout.Strokes)DrawLine(V(stroke.A),V(stroke.B),ink,stroke.Width,true);
        foreach(var glyph in layout.Glyphs)
        {
            string id=glyph.Id;if(!r.Visibility(id).Visible)continue;
            var parent=r.Program.Objects[id];
            var offset=MatrixForTerm(r,id)*NMatrix.CreateTranslation(glyph.Center);
            DrawSetTransformMatrix(basis*Convert(offset));
            Label(Text(id),Vector2.Zero,glyph.Size,Math.Max(1,glyph.Width+1),Pen(r,id),(float)r.Property(id,"progress"));
        }
        DrawSetTransformMatrix(basis);
    }
    private static NMatrix MatrixForTerm(AnimationRuntime r,string id)
    {
        float P(string key)=>(float)r.Property(id,key);
        return NMatrix.CreateScale(P("scale")*P("sx"),P("scale")*P("sy"))*
            NMatrix.CreateRotation(P("rotation")*MathF.PI/180)*NMatrix.CreateTranslation(P("x"),P("y"));
    }
    private void Polygon(Vector2[] points,Color pen,float width,float progress,bool fill)
    {
        if(fill&&progress>=.999f)
        {
            // Godot's native triangulator also guards animated fill on an
            // authored outline that was not originally filled.
            if(Geometry2D.TriangulatePolygon(points).Length==0)throw new ArithmeticException("Invalid filled polygon");
            DrawColoredPolygon(points,pen);return;
        }
        Trace(points.Append(points[0]).ToArray(),pen,width,progress,false);
    }
    private void Trace(Vector2[] points,Color pen,float width,float progress,bool arrow)
    {
        if(points.Length<2||progress<=0)return;
        Vector2 endpoint=points[^1],previous=points[^2];
        if(progress>=.9999f)DrawPolyline(points,pen,width,true);
        else
        {
            float total=0;for(int i=1;i<points.Length;i++)total+=points[i].DistanceTo(points[i-1]);
            float remaining=total*progress;var partial=new List<Vector2>{points[0]};
            for(int i=1;i<points.Length;i++)
            {
                float length=points[i].DistanceTo(points[i-1]);if(length<.00001f)continue;
                if(remaining<length){partial.Add(points[i-1].Lerp(points[i],remaining/length));break;}
                partial.Add(points[i]);remaining-=length;
            }
            if(partial.Count<2)return;
            DrawPolyline(partial.ToArray(),pen,width,true);endpoint=partial[^1];previous=partial[^2];
        }
        if(arrow&&endpoint.DistanceSquaredTo(previous)>.0001f)
        {
            Vector2 direction=(endpoint-previous).Normalized();float length=Math.Max(9,width*3);
            Vector2 back=endpoint-direction*length,side=direction.Orthogonal()*length*.45f;
            DrawColoredPolygon(new[]{endpoint,back+side,back-side},pen);
        }
    }
    private void Label(string text,Vector2 center,int size,float width,Color color,float progress=1)
    {
        if(progress<=0||text.Length==0)return;
        if(progress<1)text=text[..Math.Clamp((int)Math.Ceiling(text.Length*progress),0,text.Length)];
        var font=ThemeDB.FallbackFont;
        float actual=font.GetStringSize(text,HorizontalAlignment.Left,-1,size).X;
        if(actual>width)size=Math.Max(8,(int)(size*width/actual));
        var dim=font.GetStringSize(text,HorizontalAlignment.Left,-1,size);
        DrawString(font,center+new Vector2(-dim.X/2,(font.GetAscent(size)-font.GetDescent(size))/2),text,HorizontalAlignment.Left,-1,size,color);
    }
    private static double TickStep(double span)
    {
        double approximate=span/5, magnitude=Math.Pow(10,Math.Floor(Math.Log10(approximate)));
        double normalized=approximate/magnitude;
        return (normalized<=1?1:normalized<=2?2:normalized<=5?5:10)*magnitude;
    }
    private void DrawGraph(AnimationRuntime r,AnimationObject o,Color pen,float progress)
    {
        string id=o.Id;var b=r.GraphBounds(id);float w=(float)b.Width,h=(float)b.Height;
        var rect=new Rect2(-w/2,-h/2,w,h);
        float alpha=(float)r.Visibility(id).Alpha;
        Color Fade(Color c)=>new(c.R,c.G,c.B,c.A*alpha);
        DrawRect(rect.Grow(1),Fade(Panel));DrawRect(rect,Fade(Grid),false,1,true);
        double sx=TickStep(b.XMax-b.XMin),sy=TickStep(b.YMax-b.YMin);
        for(int i=0;i<20;i++)
        {
            double x=Math.Ceiling(b.XMin/sx)*sx+i*sx;if(x>b.XMax+sx*1e-8)break;
            float px=r.GraphLocal(id,x,b.YMin).X;
            DrawLine(new(px,-h/2),new(px,h/2),Fade(Math.Abs(x)<sx*1e-8?Axis:Grid),1,true);
            Label(x.ToString("G3",CultureInfo.InvariantCulture),new(px,h/2+12),12,58,Fade(Ink));
        }
        for(int i=0;i<20;i++)
        {
            double y=Math.Ceiling(b.YMin/sy)*sy+i*sy;if(y>b.YMax+sy*1e-8)break;
            float py=r.GraphLocal(id,b.XMin,y).Y;
            DrawLine(new(-w/2,py),new(w/2,py),Fade(Math.Abs(y)<sy*1e-8?Axis:Grid),1,true);
            Label(y.ToString("G3",CultureInfo.InvariantCulture),new(-w/2-25,py),12,48,Fade(Ink));
        }
        Label(o.Text["x_label"],new(w/2-8,h/2+27),15,100,Fade(Ink));
        Label(o.Text["y_label"],new(-w/2-20,-h/2-15),15,100,Fade(Ink));
        var points=r.GraphSamples(id);float stroke=(float)r.Property(id,"stroke");
        if(progress<=0)return;
        double end=(points.Length-1)*progress;
        for(int i=1;i<points.Length&&i-1<end;i++)
        {
            if(!points[i-1].HasValue||!points[i].HasValue)continue;
            Vector2 a=V(points[i-1]!.Value),z=V(points[i]!.Value);
            if(i>end)z=a.Lerp(z,(float)(end-i+1));
            // Avoid drawing a spurious vertical line through a discontinuity.
            if(Math.Abs(z.Y-a.Y)>h*4)continue;
            if(Clip(rect,ref a,ref z))DrawLine(a,z,pen,stroke,true);
        }
    }
    // Liang–Barsky segment clipping. The plotted rectangle is exactly the
    // rectangle used by GraphLocal and MarkerWorld.
    private static bool Clip(Rect2 rect,ref Vector2 a,ref Vector2 b)
    {
        var d=b-a;float lo=0,hi=1;
        bool Edge(float p,float q)
        {
            if(Math.Abs(p)<1e-8f)return q>=0;
            float t=q/p;
            if(p<0){if(t>hi)return false;lo=Math.Max(lo,t);}
            else{if(t<lo)return false;hi=Math.Min(hi,t);}
            return true;
        }
        if(!Edge(-d.X,a.X-rect.Position.X)||!Edge(d.X,rect.End.X-a.X)||!Edge(-d.Y,a.Y-rect.Position.Y)||!Edge(d.Y,rect.End.Y-a.Y))return false;
        b=a+d*hi;a+=d*lo;return true;
    }
}
