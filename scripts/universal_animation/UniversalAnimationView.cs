using Godot;
using System;
using System.Collections.Generic;
using System.Linq;

namespace CollegeSimulator.UniversalAnimation;

public partial class UniversalAnimationView : Control
{
    public AnimationRuntime? Runtime {get;private set;}
    public UniversalAnimationCanvas Canvas {get;private set;}=null!;
    public UniversalAnimationWorld World {get;private set;}=null!;
    private SubViewportContainer _container=null!;
    private SubViewport _viewport=null!;
    private sealed record Inset(SubViewportContainer Container,SubViewport View,Camera3D Camera);
    private readonly Dictionary<string,Inset> _insets=new();
    public int InsetCount=>_insets.Count;
    public string Mode {get;private set;}="mixed";
    public override void _Ready()
    {
        ClipContents=true;
        var background=new ColorRect{Color=new Color("#0d1929"),MouseFilter=MouseFilterEnum.Ignore};
        AddChild(background);background.SetAnchorsAndOffsetsPreset(LayoutPreset.FullRect);
        _container=new SubViewportContainer{Stretch=true,MouseFilter=MouseFilterEnum.Ignore};
        AddChild(_container);_container.SetAnchorsAndOffsetsPreset(LayoutPreset.TopLeft);
        _viewport=new SubViewport{Size=new Vector2I(1280,720),RenderTargetUpdateMode=SubViewport.UpdateMode.Always};
        _container.AddChild(_viewport);World=new UniversalAnimationWorld(_viewport);
        Canvas=new UniversalAnimationCanvas{MouseFilter=MouseFilterEnum.Ignore,ClipContents=true};
        AddChild(Canvas);Canvas.SetAnchorsAndOffsetsPreset(LayoutPreset.FullRect);
        SetMode(Mode);Resized+=FitViewport;FitViewport();
    }
    private void FitViewport()
    {
        if(_container==null||Size.X<=0||Size.Y<=0)return;
        float scale=Math.Min(Size.X/1280,Size.Y/720);
        var extent=new Vector2(1280,720)*scale;
        _container.Position=(Size-extent)/2;_container.Size=extent;
        if(Runtime!=null){World.UpdateProjections(Runtime);UpdateInsets();Canvas.Present(Runtime);}
    }
    public void SetMode(string mode)
    {
        Mode=mode;
        if(_container==null)return;
        _container.Visible=mode!="2d";Canvas.Visible=mode!="3d";
        _viewport.RenderTargetUpdateMode=mode=="2d"?SubViewport.UpdateMode.Disabled:SubViewport.UpdateMode.Always;
        UpdateInsets();
    }
    public AnimationRuntime LoadProgram(string source)
    {
        Runtime=new AnimationRuntime(AnimationProgram.Compile(source));
        World.Rebuild(Runtime);RebuildInsets();Canvas.Present(Runtime);return Runtime;
    }
    public void Clear()
    {
        Runtime=null;RebuildInsets();World.Rebuild(null);Canvas.Present(null);
    }
    public void Present()
    {
        if(Runtime==null)return;World.Present(Runtime);UpdateInsets();Canvas.Present(Runtime);
    }
    private void RebuildInsets()
    {
        foreach(var old in _insets.Values){old.Container.Hide();old.Container.QueueFree();}
        _insets.Clear();if(Runtime==null)return;
        foreach(var obj in Runtime.Program.Objects.Values.Where(o=>o.Kind=="inset"))
        {
            var container=new SubViewportContainer{Stretch=true,MouseFilter=MouseFilterEnum.Ignore};
            AddChild(container);MoveChild(container,Canvas.GetIndex());
            var viewport=new SubViewport{Size=new Vector2I(320,200),World3D=_viewport.FindWorld3D(),OwnWorld3D=false,RenderTargetUpdateMode=SubViewport.UpdateMode.Always};
            container.AddChild(viewport);
            var camera=new Camera3D{Current=true};viewport.AddChild(camera);
            _insets[obj.Id]=new(container,viewport,camera);
        }
        UpdateInsets();
    }
    private void UpdateInsets()
    {
        if(Runtime==null||_container==null)return;
        var runtime=Runtime;
        float scale=Math.Max(.001f,Math.Min(Size.X/1280,Size.Y/720));
        var offset=(Size-new Vector2(1280,720)*scale)/2;
        foreach(var (id,inset) in _insets)
        {
            var obj=runtime.Program.Objects[id];string target=obj.Text["camera"];
            var source=World.CameraFor(target);
            var visibility=runtime.Visibility(id);
            bool show=Mode!="2d"&&visibility.Visible&&visibility.Alpha>.001&&source!=null&&runtime.Visibility(target).Visible;
            inset.Container.Visible=show;inset.View.RenderTargetUpdateMode=show?SubViewport.UpdateMode.Always:SubViewport.UpdateMode.Disabled;
            if(!show)continue;
            float P(string k)=>(float)runtime.Property(id,k);
            var dimensions=new Vector2(P("width"),P("height"));
            inset.Container.Position=offset+(new Vector2(P("x"),P("y"))-dimensions/2)*scale;
            inset.Container.Size=dimensions*scale;
            inset.Container.Modulate=new Color(1,1,1,(float)visibility.Alpha);
            inset.Camera.GlobalTransform=source!.GlobalTransform;
            inset.Camera.Projection=source.Projection;inset.Camera.Size=source.Size;inset.Camera.Fov=source.Fov;
            inset.Camera.Near=source.Near;inset.Camera.Far=source.Far;
        }
    }
    public void Seek(double seconds)
    {
        if(Runtime==null)return;Runtime.Seek(seconds);Present();
    }
}
