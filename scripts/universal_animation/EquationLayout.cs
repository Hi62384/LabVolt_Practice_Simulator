using System;
using System.Collections.Generic;
using System.Linq;
using System.Numerics;
using System.Text.Json;

namespace CollegeSimulator.UniversalAnimation;

public sealed record EquationNode(string Operator,string? Id,EquationNode[] Children)
{
    public IEnumerable<string> Terms()=>Id!=null?new[]{Id}:Children.SelectMany(c=>c.Terms());
    public static EquationNode Parse(string source)
    {
        using var doc=JsonDocument.Parse(source,new JsonDocumentOptions{MaxDepth=12});
        int count=0;
        EquationNode Read(JsonElement element,int depth)
        {
            if(++count>128||depth>10)throw new FormatException("Equation node/depth budget exceeded");
            if(element.ValueKind==JsonValueKind.String)
            {
                string id=element.GetString()!;
                if(id.Length is <1 or >48)throw new FormatException("Invalid term ID");
                return new("term",id,Array.Empty<EquationNode>());
            }
            if(element.ValueKind!=JsonValueKind.Array||element.GetArrayLength()<2||element[0].ValueKind!=JsonValueKind.String)
                throw new FormatException("Notation must be a term ID or operator array");
            string op=element[0].GetString()!;
            var children=element.EnumerateArray().Skip(1).Select(e=>Read(e,depth+1)).ToArray();
            bool valid=op switch
            {
                "row"=>children.Length<=32,
                "frac" or "pow" or "sub"=>children.Length==2,
                "root"=>children.Length==1,
                "matrix"=>children.Length<=12&&children.All(c=>c.Operator=="row"&&c.Children.Length==children[0].Children.Length&&c.Children.Length<=12),
                _=>false
            };
            if(!valid)throw new FormatException("Unknown notation operator or incorrect arity: "+op);
            return new(op,null,children);
        }
        return Read(doc.RootElement,0);
    }
}

public sealed class EquationLayout
{
    public sealed record Glyph(string Id,int Size,Vector2 Center,float Width);
    public sealed record Stroke(Vector2 A,Vector2 B,float Width);
    public readonly List<Glyph> Glyphs=new();
    public readonly List<Stroke> Strokes=new();
    public float Width {get;private set;}
    public float Height {get;private set;}
    private sealed class Box
    {
        public float W,H;
        public readonly List<Glyph> Glyphs=new();
        public readonly List<Stroke> Strokes=new();
        public void Add(Box b,float x,float y)
        {
            Vector2 delta=new(x,y);
            Glyphs.AddRange(b.Glyphs.Select(g=>g with{Center=g.Center+delta}));
            Strokes.AddRange(b.Strokes.Select(s=>s with{A=s.A+delta,B=s.B+delta}));
        }
        public void Line(float x,float y,float a,float b,float width)=>Strokes.Add(new(new(x,y),new(a,b),width));
    }
    public static EquationLayout Build(EquationNode root,int font,Func<string,int,Vector2> measure)
    {
        Box Layout(EquationNode n,int size)
        {
            size=Math.Max(8,size);float gap=size*.15f,line=Math.Max(1,size*.045f);
            int Small(float factor)=>Math.Max(8,(int)Math.Round(size*factor));
            if(n.Id!=null)
            {
                Vector2 dim=measure(n.Id,size);
                if(!float.IsFinite(dim.X)||!float.IsFinite(dim.Y)||dim.X<0||dim.Y<=0)throw new ArithmeticException("Invalid measured term bounds");
                var b=new Box{W=Math.Max(1,dim.X),H=dim.Y};b.Glyphs.Add(new(n.Id,size,new(b.W/2,b.H/2),b.W));return b;
            }
            if(n.Operator=="row")
            {
                var children=n.Children.Select(c=>Layout(c,size)).ToArray();
                var b=new Box{W=children.Sum(c=>c.W)+gap*(children.Length-1),H=children.Max(c=>c.H)};
                float x=0;foreach(var c in children){b.Add(c,x,(b.H-c.H)/2);x+=c.W+gap;}return b;
            }
            if(n.Operator=="frac")
            {
                Box top=Layout(n.Children[0],Small(.86f)),bottom=Layout(n.Children[1],Small(.86f));
                var b=new Box{W=Math.Max(top.W,bottom.W)+2*gap,H=top.H+bottom.H+2*gap+line};
                b.Add(top,(b.W-top.W)/2,0);b.Line(0,top.H+gap,b.W,top.H+gap,line);
                b.Add(bottom,(b.W-bottom.W)/2,top.H+2*gap+line);return b;
            }
            if(n.Operator is "pow" or "sub")
            {
                var main=Layout(n.Children[0],size);var script=Layout(n.Children[1],Small(.64f));
                float shift=script.H*.58f;var b=new Box{W=main.W+gap*.5f+script.W,H=Math.Max(main.H+shift,script.H)};
                bool upper=n.Operator=="pow";
                b.Add(main,0,upper?shift:0);b.Add(script,main.W+gap*.5f,upper?0:b.H-script.H);return b;
            }
            if(n.Operator=="root")
            {
                var inner=Layout(n.Children[0],size);float left=size*.55f;
                var b=new Box{W=left+inner.W+gap,H=inner.H+gap};b.Add(inner,left,gap);
                b.Line(0,b.H*.58f,left*.25f,b.H*.58f,line);
                b.Line(left*.25f,b.H*.58f,left*.47f,b.H*.91f,line);
                b.Line(left*.47f,b.H*.91f,left,gap*.35f,line);
                b.Line(left,gap*.35f,b.W,gap*.35f,line);return b;
            }
            if(n.Operator=="matrix")
            {
                var rows=n.Children.Select(row=>row.Children.Select(cell=>Layout(cell,Small(.85f))).ToArray()).ToArray();
                int cols=rows[0].Length;float[] widths=Enumerable.Range(0,cols).Select(i=>rows.Max(row=>row[i].W)).ToArray();
                float[] heights=rows.Select(row=>row.Max(c=>c.H)).ToArray();
                float pad=size*.28f;
                var b=new Box{W=widths.Sum()+gap*(cols-1)+pad*4,H=heights.Sum()+gap*(rows.Length-1)+pad*2};
                float y=pad;
                for(int r=0;r<rows.Length;r++)
                {
                    float x=pad*2;
                    for(int c=0;c<cols;c++){var cell=rows[r][c];b.Add(cell,x+(widths[c]-cell.W)/2,y+(heights[r]-cell.H)/2);x+=widths[c]+gap;}
                    y+=heights[r]+gap;
                }
                b.Line(pad,0,0,0,line);b.Line(0,0,0,b.H,line);b.Line(0,b.H,pad,b.H,line);
                b.Line(b.W-pad,0,b.W,0,line);b.Line(b.W,0,b.W,b.H,line);b.Line(b.W,b.H,b.W-pad,b.H,line);return b;
            }
            throw new ArgumentException("Unsupported notation node");
        }
        var box=Layout(root,font);if(box.W>20000||box.H>20000)throw new ArithmeticException("Equation layout exceeds render budget");
        var result=new EquationLayout{Width=box.W,Height=box.H};Vector2 center=new(box.W/2,box.H/2);
        result.Glyphs.AddRange(box.Glyphs.Select(g=>g with{Center=g.Center-center}));
        result.Strokes.AddRange(box.Strokes.Select(s=>s with{A=s.A-center,B=s.B-center}));return result;
    }
}
