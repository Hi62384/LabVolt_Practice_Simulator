using Godot;
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;

namespace CollegeSimulator.UniversalAnimation;

public partial class UniversalAnimationStudio : Control
{
    private UniversalAnimationView _view=null!;
    private TextEdit _editor=null!,_properties=null!,_variables=null!,_errors=null!,_registry=null!;
    private ItemList _hierarchy=null!;
    private HSlider _timeline=null!;
    private Label _clock=null!,_stats=null!;
    private Button _play=null!;
    private OptionButton _speed=null!,_mode=null!;
    private readonly List<string> _ids=new();
    private string? _selected;
    private FileDialog _open=null!,_save=null!,_capture=null!;
    private bool _capturing;
    private double _refresh;
    private readonly Stopwatch _frame=new();
    private double _evaluationMs;
    private const string DefaultSource="res://tests/universal_animation/programs/shared_signal.anim";
    public override void _Ready()
    {
        var page=new VBoxContainer{SizeFlagsHorizontal=SizeFlags.ExpandFill,SizeFlagsVertical=SizeFlags.ExpandFill};
        AddChild(page);page.SetAnchorsAndOffsetsPreset(LayoutPreset.FullRect);
        var top=new HBoxContainer();page.AddChild(top);
        top.AddChild(new Label{Text="  Universal Animation Studio  "});
        AddButton(top,"Run",Compile);AddButton(top,"Clear",Clear);
        AddButton(top,"Import",()=>_open.PopupCenteredRatio(.75f));
        AddButton(top,"Export",()=>_save.PopupCenteredRatio(.75f));
        AddButton(top,"Capture frames",()=>_capture.PopupCenteredRatio(.75f));
        AddButton(top,"Copy tool spec",()=>DisplayServer.ClipboardSet(AnimationSchema.Describe()));
        _mode=new OptionButton();foreach(string mode in new[]{"Mixed","2D","3D"})_mode.AddItem(mode);
        _mode.ItemSelected+=i=>_view.SetMode(i==1?"2d":i==2?"3d":"mixed");top.AddChild(_mode);
        var main=new HSplitContainer{SizeFlagsVertical=SizeFlags.ExpandFill,SplitOffset=400};page.AddChild(main);
        var sourcePanel=new VBoxContainer{CustomMinimumSize=new Vector2(300,0)};main.AddChild(sourcePanel);
        sourcePanel.AddChild(new Label{Text="PROGRAM  •  one command per line"});
        _editor=new TextEdit{SizeFlagsVertical=SizeFlags.ExpandFill,SizeFlagsHorizontal=SizeFlags.ExpandFill};
        _editor.AddThemeFontSizeOverride("font_size",15);sourcePanel.AddChild(_editor);
        var right=new VSplitContainer{SizeFlagsHorizontal=SizeFlags.ExpandFill,SizeFlagsVertical=SizeFlags.ExpandFill,SplitOffset=390};main.AddChild(right);
        _view=new UniversalAnimationView{CustomMinimumSize=new Vector2(320,210),SizeFlagsVertical=SizeFlags.ExpandFill,SizeFlagsHorizontal=SizeFlags.ExpandFill};right.AddChild(_view);
        var inspector=new TabContainer{CustomMinimumSize=new Vector2(0,145),SizeFlagsVertical=SizeFlags.ExpandFill};right.AddChild(inspector);
        var objects=new HSplitContainer{Name="Scene",SplitOffset=220};inspector.AddChild(objects);
        _hierarchy=new ItemList{CustomMinimumSize=new Vector2(130,0)};objects.AddChild(_hierarchy);
        _properties=Readout("Properties");objects.AddChild(_properties);
        _hierarchy.ItemSelected+=index=>{if(index>=0&&index<_ids.Count){_selected=_ids[(int)index];Inspect();}};
        _variables=Readout("Variables and bindings");inspector.AddChild(_variables);
        _errors=Readout("Diagnostics");inspector.AddChild(_errors);
        _registry=Readout("Command registry");_registry.Text=AnimationSchema.Describe();inspector.AddChild(_registry);
        var transport=new HBoxContainer();page.AddChild(transport);
        _play=AddButton(transport,"Play",Toggle);
        AddButton(transport,"Restart",()=>Seek(0));
        AddButton(transport,"− frame",()=>Seek((_view.Runtime?.Time??0)-1.0/60));
        AddButton(transport,"+ frame",()=>Seek((_view.Runtime?.Time??0)+1.0/60));
        _timeline=new HSlider{MinValue=0,MaxValue=10,Step=.001,SizeFlagsHorizontal=SizeFlags.ExpandFill,CustomMinimumSize=new Vector2(120,0)};
        _timeline.ValueChanged+=Seek;transport.AddChild(_timeline);
        _clock=new Label{Text="0.00 / 0.00 s"};transport.AddChild(_clock);
        _speed=new OptionButton();foreach(string speed in new[]{"0.25×","0.5×","1×","2×","4×"})_speed.AddItem(speed);_speed.Select(2);
        _speed.ItemSelected+=i=>{if(_view.Runtime!=null)_view.Runtime.Speed=new[]{.25,.5,1,2,4}[(int)i];};transport.AddChild(_speed);
        _stats=new Label{Text="No scene"};page.AddChild(_stats);
        _open=Dialog(FileDialog.FileModeEnum.OpenFile);_open.AddFilter("*.anim","Animation program");_open.AddFilter("*.txt","Text");
        _open.FileSelected+=LoadFile;
        _save=Dialog(FileDialog.FileModeEnum.SaveFile);_save.AddFilter("*.anim","Animation program");_save.CurrentFile="animation.anim";
        _save.FileSelected+=path=>{try{File.WriteAllText(path,_editor.Text,new UTF8Encoding(false));_stats.Text="Saved "+Path.GetFileName(path);}catch(Exception e){_errors.Text=e.Message;}};
        _capture=Dialog(FileDialog.FileModeEnum.OpenDir);_capture.DirSelected+=CaptureSequence;
        _editor.Text=Godot.FileAccess.FileExists(DefaultSource)?Godot.FileAccess.GetFileAsString(DefaultSource):"duration 4\ncreate circle dot x=640 y=360 radius=80 filled=1\nanimate dot.x 200 1080 0 4 smooth";
        Compile();
    }
    private static TextEdit Readout(string name)=>new(){Name=name,Editable=false,SizeFlagsHorizontal=SizeFlags.ExpandFill,SizeFlagsVertical=SizeFlags.ExpandFill};
    private Button AddButton(Container parent,string text,Action action)
    {
        var button=new Button{Text=text};button.Pressed+=action;parent.AddChild(button);return button;
    }
    private FileDialog Dialog(FileDialog.FileModeEnum mode)
    {
        var dialog=new FileDialog{Access=FileDialog.AccessEnum.Filesystem,FileMode=mode};AddChild(dialog);return dialog;
    }
    private void LoadFile(string path)
    {
        if(_capturing)return;
        try
        {
            if(new FileInfo(path).Length>AnimationProgram.MaxBytes)throw new IOException("Program exceeds source byte budget");
            _editor.Text=File.ReadAllText(path);Compile();
        }
        catch(Exception ex){_errors.Text=ex.Message;}
    }
    private void Compile()
    {
        if(_capturing)return;
        _frame.Restart();
        var runtime=_view.LoadProgram(_editor.Text);_frame.Stop();_evaluationMs=_frame.Elapsed.TotalMilliseconds;
        _timeline.MaxValue=runtime.Program.Duration;_timeline.SetValueNoSignal(0);
        runtime.Speed=new[]{.25,.5,1,2,4}[_speed.Selected];
        _selected=null;_ids.Clear();_hierarchy.Clear();
        void Add(string id,int depth)
        {
            var o=runtime.Program.Objects[id];_ids.Add(id);_hierarchy.AddItem(new string(' ',depth*2)+id+"  ·  "+o.Kind);
            foreach(var child in runtime.Program.Objects.Values.Where(x=>x.Text["parent"]==id))Add(child.Id,depth+1);
        }
        foreach(var o in runtime.Program.Objects.Values.Where(x=>x.Text["parent"]==""))Add(o.Id,0);
        if(_ids.Count>0){_hierarchy.Select(0);_selected=_ids[0];}
        UpdateStatus();
    }
    private void Clear()
    {
        if(_capturing)return;
        _view.Clear();_ids.Clear();_hierarchy.Clear();_selected=null;
        _editor.Clear();_properties.Clear();_variables.Clear();_errors.Clear();_timeline.SetValueNoSignal(0);_play.Text="Play";_clock.Text="0.00 / 0.00 s";_stats.Text="No scene";
    }
    private void Toggle()
    {
        if(_capturing||_view.Runtime==null)return;
        var r=_view.Runtime;if(r.Time>=r.Program.Duration)Seek(0);
        r.Playing=!r.Playing;UpdateStatus();
    }
    private void Seek(double time)
    {
        if(_capturing||_view.Runtime==null)return;
        _view.Runtime.Playing=false;_view.Seek(time);UpdateStatus();
    }
    public override void _Process(double delta)
    {
        if(_view==null||_view.Runtime==null||_capturing)return;
        var r=_view.Runtime;
        if(r.Playing){_frame.Restart();r.Advance(delta);_view.Present();_frame.Stop();_evaluationMs=_frame.Elapsed.TotalMilliseconds;}
        _refresh+=delta;if(_refresh>=.2){_refresh=0;UpdateStatus();}
    }
    private void Inspect()
    {
        var r=_view.Runtime;if(r==null||_selected==null||!r.Program.Objects.TryGetValue(_selected,out var o)){_properties.Text="";return;}
        var s=new StringBuilder(o.Id+"  ("+o.Kind+")\n");
        foreach(var p in o.Text.Where(p=>p.Value!=""))s.AppendLine(p.Key+" = "+p.Value);
        foreach(var p in o.Numbers.Keys)s.AppendLine(p+" = "+r.Property(o.Id,p).ToString("G6",CultureInfo.InvariantCulture)+(r.Invalid.Contains(o.Id+"."+p)?"  [INVALID]":""));
        _properties.Text=s.ToString();
    }
    private void UpdateStatus()
    {
        var r=_view.Runtime;if(r==null)return;
        _timeline.SetValueNoSignal(r.Time);_clock.Text=$"{r.Time:F2} / {r.Program.Duration:F2} s";_play.Text=r.Playing?"Pause":"Play";
        _stats.Text=$"Objects {r.Program.Objects.Count}  |  3D meshes {_view.World.MeshCount}  |  geometry vertices {r.Program.Geometry.Values.Sum(g=>g.Vertices.Length)}  |  evaluation {_evaluationMs:F2} ms  |  FPS {Engine.GetFramesPerSecond()}";
        var messages=r.Program.Diagnostics.Concat(r.Diagnostics).Select(d=>$"Line {d.Line}: {d.Message}")
            .Concat(_view.World.Diagnostics).Concat(_view.Canvas.DrawDiagnostics).Take(256).ToArray();
        _errors.Text=messages.Length==0?"No diagnostics reported. Visual and scientific correctness still require review.":string.Join("\n",messages);
        var lines=new List<string>();
        foreach(var p in r.Values.Where(p=>!p.Key.Contains('.')))lines.Add(p.Key+" = "+p.Value.ToString("G6",CultureInfo.InvariantCulture));
        foreach(var b in r.Program.Bindings)lines.Add(b.Target+"  ←  "+string.Join(", ",b.Expression.References));
        foreach(var cue in r.Program.Cues)lines.Add("cue "+cue.Key+"  @  "+cue.Value.ToString("G6",CultureInfo.InvariantCulture)+" s");
        _variables.Text=string.Join("\n",lines);Inspect();
    }
    private async void CaptureSequence(string directory)
    {
        if(_capturing||_view.Runtime==null)return;
        if(DisplayServer.GetName()=="headless"){_errors.Text="Frame capture requires a graphical display";return;}
        var runtime=_view.Runtime;double saved=runtime.Time;bool playing=runtime.Playing;
        runtime.Playing=false;_capturing=true;
        try
        {
            for(int i=0;i<9;i++)
            {
                _view.Seek(runtime.Program.Duration*i/8);
                await ToSignal(GetTree(),SceneTree.SignalName.ProcessFrame);
                await ToSignal(RenderingServer.Singleton,RenderingServer.SignalName.FramePostDraw);
                var image=GetViewport().GetTexture().GetImage();
                var rect=_view.GetGlobalRect();var visible=GetViewport().GetVisibleRect();
                Vector2 factor=new Vector2(image.GetWidth(),image.GetHeight())/visible.Size;
                var crop=new Rect2I((Vector2I)(rect.Position*factor),(Vector2I)(rect.Size*factor)).Intersection(new Rect2I(0,0,image.GetWidth(),image.GetHeight()));
                if(crop.Size.X<=0||crop.Size.Y<=0||image.GetRegion(crop).SavePng(Path.Combine(directory,$"frame-{i:D3}.png"))!=Error.Ok)throw new IOException("Failed to save frame "+i);
            }
        }
        catch(Exception ex){_errors.Text=ex.Message;}
        finally{_capturing=false;_view.Seek(saved);runtime.Playing=playing;UpdateStatus();}
    }
}
