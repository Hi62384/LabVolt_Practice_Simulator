using System;
using System.Collections.Generic;
using System.Linq;

namespace CollegeSimulator.UniversalAnimation;

// Fixed-step fourth-order Runge-Kutta. Precompute within finite storage and
// instruction budgets, then seek by interpolating between samples. The same
// time always produces the same state, irrespective of frame rate or seeks.
public sealed class SimulationTrajectory
{
    private readonly string[] _states;
    private readonly double[] _samples;
    private readonly double _step;
    private int _last;
    private string? _failure;
    public SimulationTrajectory(AnimationProgram program)
    {
        _states=program.States.OrderBy(s=>s,StringComparer.Ordinal).ToArray();
        _samples=Array.Empty<double>();
        _step=program.SimulationStep;
        int n=_states.Length;
        if(n==0)return;
        if(_states.Any(program.InvalidTargets.Contains)){_failure="Invalid simulation specification";return;}
        int steps=(int)Math.Ceiling(program.Duration/_step);
        if(steps>20000){_failure="Simulation step budget exceeded";return;}
        _samples=new double[(steps+1)*n];
        var index=_states.Select((s,i)=>(s,i)).ToDictionary(p=>p.s,p=>p.i,StringComparer.Ordinal);
        var expr=_states.Select(s=>program.Derivatives[s].Expression).ToArray();
        var budget=new AnimationExpression.Budget(12_000_000);
        var current=_states.Select(s=>program.Initial[s]).ToArray();
        var scratch=new double[n];
        var a=new double[n];var b=new double[n];var c=new double[n];var d=new double[n];
        Array.Copy(current,_samples,n);
        void Evaluate(double time,double[] values,double[] output)
        {
            double Read(string key)=>key=="t"?time:index.TryGetValue(key,out int i)?values[i]:program.Initial[key];
            for(int i=0;i<n;i++)output[i]=expr[i].Evaluate(Read,budget);
        }
        void Stage(double[] slope,double delta)
        {
            for(int i=0;i<n;i++)scratch[i]=Checked(current[i]+delta*slope[i]);
        }
        try
        {
            for(int step=0;step<steps;step++)
            {
                double t=step*_step,h=Math.Min(_step,program.Duration-t);
                Evaluate(t,current,a);Stage(a,h/2);
                Evaluate(t+h/2,scratch,b);Stage(b,h/2);
                Evaluate(t+h/2,scratch,c);Stage(c,h);
                Evaluate(t+h,scratch,d);
                for(int i=0;i<n;i++)scratch[i]=Checked(current[i]+h*(a[i]+2*b[i]+2*c[i]+d[i])/6);
                Array.Copy(scratch,current,n);Array.Copy(current,0,_samples,(step+1)*n,n);
                _last=step+1;
            }
        }
        catch(Exception ex) when(ex is ArithmeticException or ArgumentException or InvalidOperationException)
        {_failure="Simulation stopped at "+(_last*_step).ToString("G6",System.Globalization.CultureInfo.InvariantCulture)+" s: "+ex.Message;}
        Duration=program.Duration;
    }
    private double Duration {get;}
    private static double Checked(double value)
    {
        if(!double.IsFinite(value)||Math.Abs(value)>1e12)throw new ArithmeticException("Simulation state exceeds finite range");
        return value;
    }
    public void Apply(double time,Dictionary<string,double> values,HashSet<string> invalid,List<AnimationDiagnostic> diagnostics)
    {
        int n=_states.Length;if(n==0)return;
        double lastTime=Math.Min(Duration,_last*_step);
        if(_samples.Length==0||time>lastTime+1e-10)
        {
            invalid.UnionWith(_states);
            if(diagnostics.Count<128)diagnostics.Add(new(0,_failure??"Simulation time exceeds computed range"));
            return;
        }
        int lo=Math.Min(_last,(int)Math.Floor(time/_step)),hi=Math.Min(lo+1,_last);
        double t0=Math.Min(Duration,lo*_step),t1=Math.Min(Duration,hi*_step);
        double blend=t1>t0?Math.Clamp((time-t0)/(t1-t0),0,1):0;
        for(int i=0;i<n;i++)values[_states[i]]=_samples[lo*n+i]*(1-blend)+_samples[hi*n+i]*blend;
    }
}
