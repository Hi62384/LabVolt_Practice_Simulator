using Godot;
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json;

namespace CollegeSimulator.UniversalAnimation;

// Runs the real public renderer. CLI file access is developer-controlled, not
// reachable by animation-language commands.
public partial class UniversalAnimationProbe : Node
{
    public override async void _Ready()
    {
        try
        {
            var args=OS.GetCmdlineUserArgs();
            string? capture=args.FirstOrDefault(a=>a.StartsWith("--capture="))?[10..];
            string? external=args.FirstOrDefault(a=>a.StartsWith("--program="))?[10..];
            bool graphical=DisplayServer.GetName()!="headless";
            if(capture!=null&&!graphical)throw new InvalidOperationException("Capture needs a graphical display");
            if(capture!=null)Directory.CreateDirectory(capture);
            var view=new UniversalAnimationView();
            AddChild(view);view.SetAnchorsAndOffsetsPreset(Control.LayoutPreset.FullRect);
            // The probe root is a Control in its scene, so the view fits the
            // viewport without depending on the main game's menu.
            await ToSignal(GetTree(),SceneTree.SignalName.ProcessFrame);
            const string directory="res://tests/universal_animation/programs/";
            var programs=external!=null?new[]{external}:DirAccess.GetFilesAt(directory).Where(n=>n.EndsWith(".txt")).OrderBy(n=>n,StringComparer.Ordinal).Select(n=>directory+n).ToArray();
            if(external==null)Require(programs.Length>=14,"Expected comprehensive independent demonstrations");
            var reports=new List<object>();
            foreach(string path in programs)
            {
                string source=path.StartsWith("res://")?Godot.FileAccess.GetFileAsString(path):ReadBounded(path);
                var r=view.LoadProgram(source);
                Require(r.Program.Diagnostics.Count==0,path+": "+string.Join("; ",r.Program.Diagnostics.Select(d=>$"{d.Line}: {d.Message}")));
                if(external==null)Require(r.Program.Objects.Count>=5,"Expected a nontrivial scene");
                string name=Path.GetFileNameWithoutExtension(path);
                foreach(double fraction in new[]{.08,.25,.43,.67,.91})
                {
                    view.Seek(r.Program.Duration*fraction);
                    await ToSignal(GetTree(),SceneTree.SignalName.ProcessFrame);
                    if(graphical)await ToSignal(RenderingServer.Singleton,RenderingServer.SignalName.FramePostDraw);
                    Require(r.Diagnostics.Count==0,name+" at "+r.Time+": "+string.Join("; ",r.Diagnostics.Select(d=>$"{d.Line}: {d.Message}")));
                    Require(view.World.Diagnostics.Count==0,string.Join("; ",view.World.Diagnostics));
                    Require(view.Canvas.DrawDiagnostics.Count==0,string.Join("; ",view.Canvas.DrawDiagnostics));
                    if(name=="shared_signal")
                    {
                        Require(view.World.MeshCount>=5,"Expected actual 3D mesh instances");
                        Require(r.MarkerWorld("tracer").HasValue,"Graph marker must remain on plot");
                        Require(view.World.NodeFor("mechanism")!=null,"Real scene hierarchy not created");
                        Require(Math.Abs(view.World.NodeFor("mechanism")!.RotationDegrees.Z-r.Property("mechanism","rotation"))<.01,"3D animation did not update");
                    }
                    if(name=="mathematical_surface")
                    {
                        var mesh=r.DeformedMesh("surface");Require(mesh!=null&&mesh.Vertices.Length>100,"Dynamic surface unavailable");
                        Require(r.Program.Equations.ContainsKey("derivation")&&r.TangentLocal("slope").HasValue,"Expected structured derivation and tangent");
                    }
                    if(name=="planetary_motion")Require(!r.Invalid.Contains("px")&&r.Get("radius")>.4,"Orbital state invalid");
                    if(name=="stellar_collapse")Require(r.Visibility("explosion_origin").Visible&&r.ScreenSpace("ejecta"),"3D projection anchor did not resolve");
                    if(name=="circuit_pcb")Require(r.Program.Objects.Values.Count(o=>o.Kind=="connection")>=10,"Parallel branch topology incomplete");
                    if(name=="mixed_presentation")Require(view.InsetCount==1,"Second camera view not constructed");
                    if(name=="network_kinematics")
                    {
                        Require(r.NetworkRoute("best")!=null,"Network routing failed");
                        Require(System.Numerics.Vector2.Distance(r.WorldOrigin("tip"),r.WorldOrigin("target"))<.01,"Inverse kinematic target mismatch");
                    }
                    if(capture!=null)
                    {
                        var image=GetViewport().GetTexture().GetImage();
                        int w=image.GetWidth(),h=image.GetHeight();
                        Require(w>400&&h>250,"Invalid graphical capture");
                        foreach(var marker in r.Program.Objects.Values.Where(o=>o.Kind=="marker"&&r.Visibility(o.Id).Visible))
                        {
                            var world=r.MarkerWorld(marker.Id);Require(world.HasValue,"Visible marker has no graph position: "+marker.Id);
                            var point=view.Canvas.ToView(marker.Id,world!.Value);
                            var ratio=new Vector2(w,h)/GetViewport().GetVisibleRect().Size;
                            var center=point*ratio;bool yellow=false;
                            for(int y=-5;y<=5;y++)for(int x=-5;x<=5;x++)
                            {
                                int px=Math.Clamp((int)center.X+x,0,w-1),py=Math.Clamp((int)center.Y+y,0,h-1);
                                Color c=image.GetPixel(px,py);
                                if(c.R>.80&&c.G>.60&&c.B<.55)yellow=true;
                            }
                            Require(yellow,"Marker color absent at exact transformed graph coordinate");
                        }
                        int different=0;var bg=image.GetPixel(0,0);
                        for(int y=0;y<h;y+=8)for(int x=0;x<w;x+=8)
                        {
                            Color c=image.GetPixel(x,y);
                            if(Math.Abs(c.R-bg.R)+Math.Abs(c.G-bg.G)+Math.Abs(c.B-bg.B)>.18)different++;
                        }
                        Require(different>100,"Rendered image appears nearly blank");
                        string png=Path.Combine(capture,name+"-"+fraction.ToString("F2",System.Globalization.CultureInfo.InvariantCulture)+".png");
                        Require(image.SavePng(png)==Error.Ok,"Unable to save "+png);
                    }
                    reports.Add(new{program=name,time=r.Time,objects=r.Program.Objects.Count,meshes=view.World.MeshCount});
                }
            }
            // Stress actual native drawing, hierarchy and repeated scene replacement.
            double stressMs=0;
            if(external==null)
            {
                const string stressSource="""
                    duration 2
                    repeat 24 i
                     repeat 16 j
                      create circle dot@i@_@j@ radius=3 filled=1 color=84caff
                      bind dot@i@_@j@.x = 15+20*@i@
                      bind dot@i@_@j@.y = 80+32*@j@+5*sin(t+@i@)
                      create sphere ball@i@_@j@ radius=.055 color=68c8b8
                      bind ball@i@_@j@.x = 1+@i@*.18
                      bind ball@i@_@j@.y = -2+@j@*.22+.1*sin(t+@i@)
                      bind ball@i@_@j@.z = .1*cos(t+@j@)
                     end
                    end
                    """;
                var watch=System.Diagnostics.Stopwatch.StartNew();var stress=view.LoadProgram(stressSource);
                Require(stress.Program.Diagnostics.Count==0&&stress.Program.Objects.Count==768,"Native stress scene failed to construct");
                for(int i=0;i<12;i++)
                {
                    view.Seek(i/6.0);await ToSignal(GetTree(),SceneTree.SignalName.ProcessFrame);
                    if(graphical)await ToSignal(RenderingServer.Singleton,RenderingServer.SignalName.FramePostDraw);
                    Require(stress.Diagnostics.Count==0&&view.Canvas.DrawDiagnostics.Count==0&&view.World.Diagnostics.Count==0,"Stress scene diagnostics");
                }
                Require(view.World.MeshCount==384,"Stress mesh count");
                stressMs=watch.Elapsed.TotalMilliseconds;
                for(int i=0;i<3;i++)
                {
                    view.LoadProgram("duration 1\ncreate sphere ball");await ToSignal(GetTree(),SceneTree.SignalName.ProcessFrame);
                    Require(view.World.MeshCount==1&&view.InsetCount==0,"Repeated scene rebuild retained old resources");
                }
            }
            // Scene replacement and cleanup must not leave the former objects active.
            view.Clear();await ToSignal(GetTree(),SceneTree.SignalName.ProcessFrame);
            Require(view.Runtime==null&&view.World.InstanceCount==0,"Scene reset failed");
            // Exercise the actual studio's construction and default program too.
            var studio=GD.Load<PackedScene>("res://scenes/universal_animation/Studio.tscn").Instantiate();
            AddChild(studio);await ToSignal(GetTree(),SceneTree.SignalName.ProcessFrame);
            studio.QueueFree();await ToSignal(GetTree(),SceneTree.SignalName.ProcessFrame);
            string json=JsonSerializer.Serialize(new{graphical,frames=reports,stressMs,passed=true});
            GD.Print("UNIVERSAL_ANIMATION_NATIVE PASS "+json);
            if(capture!=null)File.WriteAllText(Path.Combine(capture,"result.json"),json);
            GetTree().Quit(0);
        }
        catch(Exception ex){GD.PushError("UNIVERSAL_ANIMATION_NATIVE FAIL "+ex);GetTree().Quit(1);}
    }
    private static void Require(bool condition,string message){if(!condition)throw new InvalidOperationException(message);}
    private static string ReadBounded(string path)
    {
        if(new FileInfo(path).Length>AnimationProgram.MaxBytes)throw new IOException("Program exceeds source limit");
        return File.ReadAllText(path);
    }
}
