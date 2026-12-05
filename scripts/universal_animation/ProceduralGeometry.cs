using System;
using System.Collections.Generic;
using System.Linq;
using System.Numerics;

namespace CollegeSimulator.UniversalAnimation;

public static class ProceduralGeometry
{
    public sealed record MeshData(Vector3[] Vertices,int[] Triangles);
    public static Vector2[] Bezier(Vector2[] points,int samples)
    {
        if(points.Length is not (3 or 4))throw new FormatException("Bezier needs three or four control points");
        var output=new Vector2[samples];
        for(int i=0;i<samples;i++)
        {
            float t=(float)i/(samples-1),s=1-t;
            output[i]=points.Length==3?s*s*points[0]+2*s*t*points[1]+t*t*points[2]:
                s*s*s*points[0]+3*s*s*t*points[1]+3*s*t*t*points[2]+t*t*t*points[3];
        }
        return output;
    }
    public static Vector2[] Regular(int sides,float radius)
    {
        var output=new Vector2[sides];
        for(int i=0;i<sides;i++){float a=(float)(Math.Tau*i/sides-Math.PI/2);output[i]=new(MathF.Cos(a)*radius,MathF.Sin(a)*radius);}
        return output;
    }
    private static double Cross(Vector2 a,Vector2 b,Vector2 c)=>(double)(b.X-a.X)*(c.Y-a.Y)-(double)(b.Y-a.Y)*(c.X-a.X);
    private static bool On(Vector2 a,Vector2 b,Vector2 p)=>Math.Abs(Cross(a,b,p))<1e-7&&
        p.X>=Math.Min(a.X,b.X)&&p.X<=Math.Max(a.X,b.X)&&p.Y>=Math.Min(a.Y,b.Y)&&p.Y<=Math.Max(a.Y,b.Y);
    private static bool Intersects(Vector2 a,Vector2 b,Vector2 c,Vector2 d)
    {
        double x=Cross(a,b,c),y=Cross(a,b,d),z=Cross(c,d,a),w=Cross(c,d,b);
        return (x*y<0&&z*w<0)||On(a,b,c)||On(a,b,d)||On(c,d,a)||On(c,d,b);
    }
    // Ear clipping of a simple concave polygon. Degenerate and self-crossing
    // polygons are rejected; no triangle fan over an arbitrary concave outline.
    public static int[] Triangulate(Vector2[] p)
    {
        if(p.Length is <3 or >256)throw new FormatException("Filled polygon needs 3–256 points");
        double area=0;
        for(int i=0;i<p.Length;i++)
        {
            int j=(i+1)%p.Length;
            if(Vector2.DistanceSquared(p[i],p[j])<1e-10)throw new FormatException("Duplicate polygon vertices");
            area+=(double)p[i].X*p[j].Y-(double)p[j].X*p[i].Y;
            for(int k=i+1;k<p.Length;k++)
            {
                int l=(k+1)%p.Length;
                if(i==k||j==k||i==l)continue;
                if(Intersects(p[i],p[j],p[k],p[l]))throw new FormatException("Self-intersecting polygon");
            }
        }
        if(Math.Abs(area)<1e-7)throw new FormatException("Degenerate polygon");
        var remaining=Enumerable.Range(0,p.Length).ToList();if(area<0)remaining.Reverse();
        var triangles=new List<int>();
        while(remaining.Count>3)
        {
            bool found=false;
            for(int k=0;k<remaining.Count;k++)
            {
                int a=remaining[(k+remaining.Count-1)%remaining.Count],b=remaining[k],c=remaining[(k+1)%remaining.Count];
                if(Cross(p[a],p[b],p[c])<=1e-7)continue;
                bool blocked=remaining.Any(i=>i!=a&&i!=b&&i!=c&&Cross(p[a],p[b],p[i])>=-1e-7&&Cross(p[b],p[c],p[i])>=-1e-7&&Cross(p[c],p[a],p[i])>=-1e-7);
                if(blocked)continue;
                triangles.AddRange(new[]{a,b,c});remaining.RemoveAt(k);found=true;break;
            }
            if(!found)throw new FormatException("Unable to triangulate polygon; remove collinear points");
        }
        if(Cross(p[remaining[0]],p[remaining[1]],p[remaining[2]])<=1e-7)throw new FormatException("Degenerate final triangle");
        triangles.AddRange(remaining);return triangles.ToArray();
    }
    private static Vector2[] Points2(string s)=>AnimationProgram.ReadPoints(s,2,256).Select(v=>new Vector2((float)v[0],(float)v[1])).ToArray();
    private static Vector3[] Points3(string s,int maximum)=>AnimationProgram.ReadPoints(s,3,maximum).Select(v=>new Vector3((float)v[0],(float)v[1],(float)v[2])).ToArray();
    public static MeshData Build(string kind,Dictionary<string,double> n,Dictionary<string,string> s,AnimationExpression.Budget? budget=null)
    {
        switch(kind)
        {
            case "mesh":
                var verts=Points3(s["vertices"],2048);var indices=AnimationProgram.ReadIndices(s["triangles"],verts.Length);
                if(verts.Length<3||indices.Length<3)throw new FormatException("Mesh requires vertices and triangles");
                return new(verts,indices);
            case "surface":return Surface(n,s,budget??new AnimationExpression.Budget());
            case "lathe":return Lathe(Points2(s["profile"]),(int)n["segments"]);
            case "extrude":return Extrude(Points2(s["profile"]),(float)n["depth"]);
            case "tube":return Tube(Points3(s["path"],256),(float)n["radius"],(int)n["segments"]);
            default:throw new FormatException("Unknown mesh constructor");
        }
    }
    private static void Quad(List<int> t,int a,int b,int c,int d)
    {
        t.AddRange(new[]{a,b,c,a,c,d});
    }
    private static MeshData Surface(Dictionary<string,double> n,Dictionary<string,string> s,AnimationExpression.Budget budget)
    {
        var expressions=new[]{"x_fn","y_fn","z_fn"}.Select(k=>AnimationExpression.Parse(s[k])).ToArray();
        if(expressions.Any(e=>e.References.Any(r=>r!="u"&&r!="v")))throw new FormatException("Static surface expressions may reference u and v only");
        if(n["u_min"]>=n["u_max"]||n["v_min"]>=n["v_max"])throw new FormatException("Invalid surface domain");
        int rows=(int)n["rows"],cols=(int)n["columns"];var vertices=new Vector3[rows*cols];var indices=new List<int>();
        for(int r=0;r<rows;r++)for(int c=0;c<cols;c++)
        {
            double u=n["u_min"]+(n["u_max"]-n["u_min"])*c/(cols-1),v=n["v_min"]+(n["v_max"]-n["v_min"])*r/(rows-1);
            double Eval(int i){double a=expressions[i].Evaluate(k=>k=="u"?u:v,budget);if(Math.Abs(a)>10000)throw new FormatException("Surface coordinate budget exceeded");return a;}
            vertices[r*cols+c]=new((float)Eval(0),(float)Eval(1),(float)Eval(2));
            if(r+1<rows&&c+1<cols){int k=r*cols+c;Quad(indices,k,k+cols,k+cols+1,k+1);}
        }
        return new(vertices,indices.ToArray());
    }
    private static MeshData Lathe(Vector2[] profile,int segments)
    {
        if(profile.Length<2||profile.Any(p=>p.X<0))throw new FormatException("Lathe profile uses nonnegative radius and height");
        var vertices=new Vector3[profile.Length*segments];var indices=new List<int>();
        for(int i=0;i<profile.Length;i++)for(int j=0;j<segments;j++)
        {
            float angle=(float)(Math.Tau*j/segments);
            vertices[i*segments+j]=new(profile[i].X*MathF.Cos(angle),profile[i].Y,profile[i].X*MathF.Sin(angle));
            if(i+1<profile.Length)Quad(indices,i*segments+j,(i+1)*segments+j,(i+1)*segments+(j+1)%segments,i*segments+(j+1)%segments);
        }
        return new(vertices,indices.ToArray());
    }
    private static MeshData Extrude(Vector2[] outline,float depth)
    {
        int[] caps=Triangulate(outline);int n=outline.Length;
        var vertices=outline.Select(p=>new Vector3(p,-depth/2)).Concat(outline.Select(p=>new Vector3(p,depth/2))).ToArray();
        var triangles=new List<int>();var boundary=Enumerable.Range(0,n).ToArray();
        double area=0;for(int i=0;i<n;i++)area+=Cross(Vector2.Zero,outline[i],outline[(i+1)%n]);
        if(area<0)Array.Reverse(boundary);
        for(int i=0;i<caps.Length;i+=3)
        {
            int a=caps[i],b=caps[i+1],c=caps[i+2];triangles.AddRange(new[]{c,b,a,a+n,b+n,c+n});
        }
        for(int i=0;i<n;i++){int a=boundary[i],b=boundary[(i+1)%n];Quad(triangles,a,b,b+n,a+n);}
        return new(vertices,triangles.ToArray());
    }
    private static MeshData Tube(Vector3[] path,float radius,int segments)
    {
        if(path.Length<2)throw new FormatException("Tube requires a path");
        var vertices=new Vector3[path.Length*segments];var indices=new List<int>();Vector3 normal=Vector3.UnitY;
        for(int i=0;i<path.Length;i++)
        {
            Vector3 delta=path[Math.Min(i+1,path.Length-1)]-path[Math.Max(0,i-1)];
            if(delta.LengthSquared()<1e-8)throw new FormatException("Degenerate tube tangent");
            Vector3 tangent=Vector3.Normalize(delta);
            normal-=tangent*Vector3.Dot(normal,tangent);
            if(normal.LengthSquared()<1e-6){normal=Math.Abs(tangent.X)<.8?Vector3.UnitX:Vector3.UnitZ;normal-=tangent*Vector3.Dot(normal,tangent);}
            normal=Vector3.Normalize(normal);var binormal=Vector3.Cross(tangent,normal);
            for(int j=0;j<segments;j++)
            {
                float a=(float)(Math.Tau*j/segments);
                vertices[i*segments+j]=path[i]+radius*(MathF.Cos(a)*normal+MathF.Sin(a)*binormal);
                if(i+1<path.Length)Quad(indices,i*segments+j,i*segments+(j+1)%segments,(i+1)*segments+(j+1)%segments,(i+1)*segments+j);
            }
        }
        return new(vertices,indices.ToArray());
    }
}
