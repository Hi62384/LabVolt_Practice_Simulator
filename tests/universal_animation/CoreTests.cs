using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Linq;
using System.Numerics;
using System.Text.Json;
using CollegeSimulator.UniversalAnimation;

static class CoreTests
{
    static int count;
    static void Check(bool result,string message){count++;if(!result)throw new Exception(message);}
    static void Near(double a,double b,double tolerance=1e-5)=>Check(Math.Abs(a-b)<=tolerance,$"{a} != {b}");
    static void Reject(Action action)
    {
        bool rejected=false;try{action();}catch(Exception e) when(e is FormatException or ArithmeticException or ArgumentException or InvalidOperationException){rejected=true;}
        Check(rejected,"Unsafe input was not rejected");
    }
    static double Eval(string s)=>AnimationExpression.Parse(s).Evaluate(_=>throw new ArgumentException(),new());
    static AnimationRuntime Load(string source)
    {
        var p=AnimationProgram.Compile(source);Check(p.Diagnostics.Count==0,string.Join("; ",p.Diagnostics.Select(d=>$"{d.Line}: {d.Message}")));return new(p);
    }
    static void Main()
    {
        Near(Eval("2^3^2"),512);Near(Eval("-2^2"),-4);Near(Eval("if(0,1/0,7)"),7);Near(Eval("1||sqrt(-1)"),1);
        Near(Eval("sin(pi/2)+log(100)"),3);Near(Eval("random(12,3)"),Eval("random(12,3)"));
        Reject(()=>Eval("1/0"));Reject(()=>AnimationExpression.Parse("OS.execute(1)"));Reject(()=>AnimationExpression.Parse(new string('(',80)+"1"+new string(')',80)));
        using(var schema=JsonDocument.Parse(AnimationSchema.Describe("graph")))Check(schema.RootElement.GetProperty("objects").TryGetProperty("graph",out _),"Machine-readable registry");
        var r=Load("""
            duration 8
            var phase 0
            var gain 2
            create group parent x=400 y=300 rotation=20 scale=1.3
            create graph g parent=parent width=500 height=300 x_min=0 x_max=6.283185307179586 y_min=-2 y_max=2 u_min=0 u_max=6.283185307179586 fn="gain*sin(u)" samples=129
            create marker m graph=g
            create value v
            bind v.value = gain*sin(phase)
            bind m.parameter = phase
            bind phase = t*pi/2
            animate gain 1 2 0 4 linear
            animate parent.rotation 20 60 0 8 smooth
            cue test 3
            """);
        r.Seek(1);Near(r.Get("phase"),Math.PI/2);Near(r.Get("gain"),1.25);Near(r.Property("v","value"),1.25);
        var local=r.GraphPoint("g",Math.PI/2)!.Value;Near(local.X,-109);Near(local.Y,-78.75);
        var expected=Vector2.Transform(local,Matrix3x2.CreateScale(1.3f)*Matrix3x2.CreateRotation((float)(r.Property("parent","rotation")*Math.PI/180))*Matrix3x2.CreateTranslation(400,300));
        Check(Vector2.Distance(expected,r.MarkerWorld("m")!.Value)<.001,"Marker lost parent rotation/scale");
        Check(Vector2.Distance(r.GraphSamples("g")[32]!.Value,local)<.001,"Graph curve/marker mismatch");
        var snapshot=r.Values.ToArray();r.Seek(7);r.Seek(1);Check(snapshot.SequenceEqual(r.Values),"Seek is not deterministic");
        r.Playing=true;r.Advance(.5);Near(r.Time,1.5);r.Playing=false;r.Advance(2);Near(r.Time,1.5);
        Check(r.SetCue("test",4)&&r.SeekCue("test"),"Cue rescheduling");Near(r.Time,4);
        r.Synchronize(2,true);r.Advance(1);Near(r.Time,2);
        var resized=Load("""
            duration 4
            create group root x=100 y=80 rotation=30
            create graph plot parent=root width=400 height=300 x_min=-2 x_max=2 y_min=-1 y_max=1 equal_axes=1 fn="sin(u)"
            create marker marker graph=plot
            animate plot.width 400 650 0 4 linear
            animate plot.y_max 1 3 0 4 linear
            bind marker.parameter = t/2
            """);
        foreach(double t in new[]{0,.5,2,3.8})
        {
            resized.Seek(t);var b=resized.GraphBounds("plot");
            Near((b.XMax-b.XMin)/b.Width,(b.YMax-b.YMin)/b.Height);
            double u=t/2;
            Vector2 manual=new((float)((u-b.XMin)/(b.XMax-b.XMin)*b.Width-b.Width/2),(float)((b.YMax-Math.Sin(u))/(b.YMax-b.YMin)*b.Height-b.Height/2));
            Check(Vector2.Distance(Vector2.Transform(manual,resized.World2("plot")),resized.MarkerWorld("marker")!.Value)<.001,"Resized equal-axis marker drift");
        }
        var broken=AnimationProgram.Compile("""
            duration 5
            create circle good x=100
            create circle bad radius=-2
            create group a parent=b
            create group b parent=a
            create graph g parent=m
            create marker m graph=g
            var x 1
            var y 2
            bind x = y+1
            bind y = x+1
            bind good.x = 2*t
            bind good.y = 1/(t-2)
            """);
        Check(broken.Diagnostics.Count>=4&&broken.Objects.ContainsKey("good")&&!broken.Objects.ContainsKey("bad"),"Localized compiler rejection");
        var safe=new AnimationRuntime(broken);safe.Seek(2);Near(safe.Property("good","x"),4);
        Check(safe.Invalid.Contains("good.y")&&safe.Invalid.Contains("x")&&!safe.Visibility("good").Visible,"Invalid numeric state not isolated");
        safe.Seek(3);Check(safe.Visibility("good").Visible,"Valid frame after numeric error not restored");
        var constructors=Load("""
            duration 3
            def part name p
             create box @name@ x=@p@
            end
            repeat 10 i
             call part item@i@ @i@
            end
            create group3 g
            create sphere child parent=g start=1 end=2
            animate g.rotation 0 90 0 1 linear
            animate g.rotation 90 180 1 1 linear
            """);
        Check(constructors.Program.Objects.Count==12,"Constructor and repeat expansion");
        Near(constructors.Property("item9","x"),9);constructors.Seek(1.5);Near(constructors.Property("g","rotation"),135);
        Check(constructors.Visibility("child").Visible,"Lifetime create");constructors.Seek(2);Check(!constructors.Visibility("child").Visible,"Lifetime remove");
        var recursion=AnimationProgram.Compile("def loop\ncall loop\nend\ncall loop\ncreate circle safe");
        Check(recursion.Diagnostics.Count>0&&recursion.Objects.ContainsKey("safe"),"Bounded recursive constructor");
        var badTrack=AnimationProgram.Compile("duration 4\nvar x 0\nanimate x 0 1 0 3\nanimate x 1 2 2 1");
        Check(badTrack.Tracks.Count==1&&badTrack.Diagnostics.Count==1,"Overlapping track rejection");
        Vector2[] concave={new(0,0),new(3,0),new(3,1),new(1,1),new(1,3),new(0,3)};
        var tris=ProceduralGeometry.Triangulate(concave);Check(tris.Length==12,"Concave triangulation");
        double area=0;for(int i=0;i<tris.Length;i+=3){Vector2 a=concave[tris[i+1]]-concave[tris[i]],b=concave[tris[i+2]]-concave[tris[i]];area+=(a.X*b.Y-a.Y*b.X)/2;}
        Near(area,5);Reject(()=>ProceduralGeometry.Triangulate(new[]{new Vector2(0,0),new Vector2(2,2),new Vector2(0,2),new Vector2(2,0)}));
        var geom=Load("""
            create extrude solid depth=2 profile=[[0,0],[3,0],[3,1],[1,1],[1,3],[0,3]]
            create tube sweep radius=0.2 segments=12 path=[[0,0,0],[0,1,0],[1,2,0]]
            create lathe revolve segments=24 profile=[[1,0],[1,2],[0.5,3]]
            create surface surface rows=7 columns=5 x_fn="u" y_fn="u*v" z_fn="v"
            create mesh custom vertices=[[0,0,0],[1,0,0],[0,1,0]] triangles=[0,1,2]
            create bezier curve points=[[0,0],[1,3],[4,0]] samples=11
            create particles particles points=[[0,0],[3,0],[3,4]] rate=0.25 count=4 closed=0
            """);
        Check(geom.Program.Geometry["solid"].Vertices.Length==12,"Extrusion vertex count");
        Check(geom.Program.Geometry["solid"].Triangles.Length==60,"Extrusion side and cap triangles");
        Check(geom.Program.Geometry["sweep"].Vertices.Length==36,"Tube sweep");
        Check(geom.Program.Geometry["revolve"].Vertices.Length==72,"Lathe");
        Check(geom.Program.Geometry["surface"].Vertices.Length==35,"Parametric surface");
        Near(geom.Program.Geometry["surface"].Vertices[0].Y,1);
        Near(geom.Path("curve")[5].X,1.5);Near(geom.Path("curve")[5].Y,1.5);
        geom.Seek(2);Near(geom.Particle("particles",0).X,3);Near(geom.Particle("particles",0).Y,.5);
        foreach(var mesh in geom.Program.Geometry.Values)Check(mesh.Triangles.All(i=>i>=0&&i<mesh.Vertices.Length),"Mesh index bounds");
        var staticBinding=AnimationProgram.Compile("create surface s\nbind s.rows = 12");
        Check(staticBinding.Diagnostics.Count>0,"Compile-time geometry property accepted as dynamic");
        var oscillator=Load("""
            duration 8
            simstep 0.005
            state position 1
            state velocity 0
            derive position = velocity
            derive velocity = -position
            create circle mass
            bind mass.x = 640+100*position
            """);
        oscillator.Seek(Math.PI/2);Near(oscillator.Get("position"),0,.00001);Near(oscillator.Get("velocity"),-1,.00001);
        oscillator.Seek(7);oscillator.Seek(Math.PI/2);Near(oscillator.Get("velocity"),-1,.00001);
        oscillator.Seek(2*Math.PI);Near(oscillator.Get("position"),1,.00001);
        var partial=Load("duration 1.005\nsimstep 0.01\nstate z 0\nderive z = 1");
        partial.Seek(1.005);Near(partial.Get("z"),1.005);
        var singular=Load("duration 2\nsimstep 0.01\nstate q 0\nderive q = 1/(1-t)");
        singular.Seek(2);Check(singular.Invalid.Contains("q")&&singular.Diagnostics.Count>0,"Failed simulation state was not isolated");
        singular.Seek(.2);Near(singular.Get("q"),-Math.Log(.8),.00001);
        var missing=AnimationProgram.Compile("state x 1\nderive x = unknown");
        Check(missing.Diagnostics.Count>0&&new AnimationRuntime(missing).Invalid.Contains("x"),"Invalid derivative");
        var over=AnimationProgram.Compile("duration 3600\nstate x 0\nderive x = 1");
        Check(over.Diagnostics.Count>0&&new AnimationRuntime(over).Invalid.Contains("x"),"Simulation step cap");
        var layout=Load("""
            duration 4
            create rect box x=400 y=300 width=100 height=40
            create circle ball radius=20
            place ball right_of box 10
            create camera2 cam x=400 y=300 zoom=2
            create label overlay x=50 y=50 screen=1 text="HUD"
            animate box.rotation 0 90 0 4 linear
            """);
        Near(layout.Property("ball","x"),480);Near(layout.Property("ball","y"),300);
        layout.Seek(4);Near(layout.Property("ball","x"),450);
        Check(Vector2.Distance(layout.Project2("ball",layout.WorldOrigin("ball")),new(740,360))<.001,"Camera projection");
        Check(layout.Project2("overlay",new(50,50))==new Vector2(50,50),"Screen overlay moved with camera");
        var eq=Load("""
            duration 3
            create equation eq notation=["row","lhs","equal",["frac",["pow","x","two"],["root","den"]]]
            create term lhs parent=eq text="F"
            create term equal parent=eq text="="
            create term x parent=eq text="x"
            create term two parent=eq text="2"
            create term den parent=eq text="n"
            animate x.alpha 0 1 0 3
            """);
        var notation=EquationLayout.Build(eq.Program.Equations["eq"],40,(_,size)=>new Vector2(size*.5f,size));
        Check(notation.Glyphs.Count==5&&notation.Strokes.Count==5,"Structured notation glyphs and rules");
        var num=notation.Glyphs.Single(g=>g.Id=="x");var den=notation.Glyphs.Single(g=>g.Id=="den");Check(num.Center.Y<den.Center.Y,"Fraction vertical arrangement");
        Check(notation.Glyphs.Single(g=>g.Id=="two").Size<num.Size,"Exponent scale");
        eq.Seek(1.5);Near(eq.Property("x","alpha"),.5);
        var matrix=EquationNode.Parse("[\"matrix\",[\"row\",\"a\",\"b\"],[\"row\",\"c\",\"d\"]]");
        var mat=EquationLayout.Build(matrix,40,(_,size)=>new Vector2(size,size));
        Check(mat.Glyphs.Count==4&&mat.Strokes.Count==6,"Matrix layout");
        Check(mat.Glyphs[0].Center.X==mat.Glyphs[2].Center.X,"Matrix alignment");
        var badEquation=AnimationProgram.Compile("create equation e1 notation=[\"frac\",\"a\",\"missing\"]\ncreate term a parent=e1");
        Check(badEquation.Diagnostics.Count>0&&!new AnimationRuntime(badEquation).Visibility("e1").Visible,"Invalid notation isolation");
        var parametric=Load("""
            duration 4
            create curve curve x_fn="100*cos(tau*u)" y_fn="50*sin(tau*u+t)" samples=5
            create cloud swarm count=8 x_fn="i*10" y_fn="t*u" size_fn="1+u"
            create field field x_fn="-v" y_fn="u"
            create surface flexible rows=4 columns=4 x_fn="u" z_fn="v" y_fn="0" deform_y="sin(t)*x*z"
            """);
        parametric.Seek(Math.PI/2);
        var curve=parametric.CurveSamples("curve");Near(curve[0]!.Value.X,100);Near(curve[0]!.Value.Y,50);
        var cloud=parametric.EvaluateParametric("swarm",.5,index:3)!;Near(cloud[0],30);Near(cloud[1],Math.PI/4);Near(cloud[2],1.5);
        var field=parametric.EvaluateParametric("field",.5,.25)!;Near(field[0],-.25);Near(field[1],.5);
        var deformed=parametric.DeformedMesh("flexible")!;Near(deformed.Vertices[0].Y,1);
        parametric.Seek(0);Near(parametric.DeformedMesh("flexible")!.Vertices[0].Y,0);
        var malformedParametric=AnimationProgram.Compile("create field f x_fn=\"unknown\"");
        Check(malformedParametric.Diagnostics.Count>0&&!new AnimationRuntime(malformedParametric).Visibility("f").Visible,"Invalid formula isolation");
        var derivatives=Load("""
            create graph g width=464 height=448 x_min=-2 x_max=2 y_min=-4 y_max=4 fn="u^2"
            create tangent tan graph=g parameter=1 length=100
            create tangent normal graph=g parameter=1 mode=normal length=100
            """);
        var tan=derivatives.TangentLocal("tan")!.Value;var norm=derivatives.TangentLocal("normal")!.Value;
        Vector2 dt=tan.B-tan.A,dn=norm.B-norm.A;
        Near(dt.Y/dt.X,-1,.01);Near(dn.Y/dn.X,.25,.01);
        var project=Load("""
            create group3 model
            create projected anchor target=model x=20 y=-10
            create label label parent=anchor x=5 text="attached"
            """);
        Check(!project.Visibility("anchor").Visible,"Unavailable camera projection must hide anchor");
        project.SetProjections(new Dictionary<string,Vector2>{{"anchor",new(300,350)}});
        Check(project.Visibility("label").Visible&&project.ScreenSpace("label"),"Projected hierarchy");
        Check(Vector2.Distance(project.WorldOrigin("label"),new(325,340))<.001,"Projected position plus local offset");
        project.Seek(1);Check(!project.Visibility("label").Visible,"Stale projection persisted across seek");
        var quota=Load("create cloud c count=1024");
        for(int i=0;i<32;i++)Check(quota.ReserveVisualSamples("c",1024),"Valid visual allocation");
        Check(!quota.ReserveVisualSamples("c",1),"Aggregate visual sample budget");
        quota.BeginCanvasDraw();Check(quota.ReserveVisualSamples("c",1024),"Redraw resets visual budget");
        Near(Eval("ik_base(3,4,3,4,1)"),0,.0001);Near(Eval("ik_joint(3,4,3,4,1)"),90,.0001);
        var net=Load("""
            create anchor a x=10 y=20
            create anchor b x=110 y=80
            create anchor c x=200 y=20
            create connection ab from=a to=b routing=horizontal directed=1 weight=2
            create connection bc from=b to=c weight=3
            create connection ac from=a to=c weight=10
            create route best from=a to=c
            create route reverse from=c to=a
            create route_value measure target=best
            """);
        var route=net.NetworkRoute("best")!;Near(route.Weight,5);Check(route.Edges.Select(e=>e.Id).SequenceEqual(new[]{"ab","bc"}),"Weighted route traversal");
        Near(route.Distance,160+Math.Sqrt(90*90+60*60));
        Near(net.NetworkRoute("reverse")!.Weight,10);
        Check(AnimationRuntime.PointAlong(net.ConnectionPath("ab"),.5)==new Vector2(90,20),"Orthogonal arc-length point");
        var noRoute=Load("create anchor a\ncreate anchor b\ncreate connection ab from=a to=b directed=1\ncreate route back from=b to=a");
        Check(noRoute.NetworkRoute("back")==null,"Directed route must not traverse backward");
        var stress=Load("""
            duration 10
            repeat 256 i
             create circle a@i@ radius=3
             bind a@i@.x = @i@+cos(t)
            end
            repeat 256 i
             create circle b@i@ radius=3
             bind b@i@.y = @i@+sin(a@i@.x)
            end
            repeat 256 i
             create sphere c@i@ radius=0.1
             bind c@i@.ry = b@i@.y*5
            end
            """);
        Check(stress.Program.Objects.Count==768,"Stress object count");var sw=Stopwatch.StartNew();
        for(int i=0;i<120;i++){stress.Seek(i/12.0);Check(stress.Diagnostics.Count==0,"Stress runtime error");}
        sw.Stop();Check(sw.Elapsed.TotalSeconds<30,"Stress run exceeded generous regression budget");
        var tooMany=AnimationProgram.Compile("repeat 256 i\nrepeat 5 j\ncreate circle a@i@_@j@\nend\nend");
        Check(tooMany.Objects.Count==AnimationProgram.MaxObjects&&tooMany.Diagnostics.Count>0,"Object budget not enforced");
        var huge=AnimationProgram.Compile(new string('x',AnimationProgram.MaxBytes+1));
        Check(huge.Objects.Count==0&&huge.Diagnostics.Count>0,"Source budget not enforced");
        Console.WriteLine($"UNIVERSAL_ANIMATION_CORE PASS {count} assertions; 768 objects x 120 seeks: {sw.Elapsed.TotalMilliseconds:F1} ms");
    }
}
