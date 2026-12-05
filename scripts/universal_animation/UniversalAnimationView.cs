using Godot;
using System;

namespace CollegeSimulator.UniversalAnimation;

public partial class UniversalAnimationView : Control
{
    public AnimationRuntime? Runtime {get;private set;}
    public UniversalAnimationCanvas Canvas {get;private set;}=null!;
    public UniversalAnimationWorld World {get;private set;}=null!;
    private SubViewportContainer _container=null!;
    private SubViewport _viewport=null!;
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
        if(Runtime!=null){World.UpdateProjections(Runtime);Canvas.Present(Runtime);}
    }
    public void SetMode(string mode)
    {
        Mode=mode;
        if(_container==null)return;
        _container.Visible=mode!="2d";Canvas.Visible=mode!="3d";
        _viewport.RenderTargetUpdateMode=mode=="2d"?SubViewport.UpdateMode.Disabled:SubViewport.UpdateMode.Always;
    }
    public AnimationRuntime LoadProgram(string source)
    {
        Runtime=new AnimationRuntime(AnimationProgram.Compile(source));
        World.Rebuild(Runtime);Canvas.Present(Runtime);return Runtime;
    }
    public void Clear()
    {
        Runtime=null;World.Rebuild(null);Canvas.Present(null);
    }
    public void Present()
    {
        if(Runtime==null)return;World.Present(Runtime);Canvas.Present(Runtime);
    }
    public void Seek(double seconds)
    {
        if(Runtime==null)return;Runtime.Seek(seconds);Present();
    }
}
