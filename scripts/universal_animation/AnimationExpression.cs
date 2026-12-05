using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text.RegularExpressions;

namespace CollegeSimulator.UniversalAnimation;

// Pure numeric interpreter. No Godot object, reflection, member invocation,
// filesystem, networking or general-purpose language evaluation is exposed.
public sealed class AnimationExpression
{
    private readonly Term _root;
    public IReadOnlyCollection<string> References { get; }
    private AnimationExpression(Term root, HashSet<string> references)
    {
        _root = root;
        References = references.OrderBy(s => s, StringComparer.Ordinal).ToArray();
    }

    public sealed class Budget
    {
        private int _remaining;
        public Budget(int instructions = 2_000_000) => _remaining = instructions;
        internal void Spend()
        {
            if (--_remaining < 0) throw new InvalidOperationException("Expression instruction budget exhausted");
        }
    }

    private abstract record Term
    {
        public abstract double Eval(Func<string, double> get, Budget budget);
    }
    private sealed record Literal(double Value) : Term
    {
        public override double Eval(Func<string, double> get, Budget budget) { budget.Spend(); return Value; }
    }
    private sealed record Reference(string Name) : Term
    {
        public override double Eval(Func<string, double> get, Budget budget) { budget.Spend(); return Finite(get(Name)); }
    }
    private sealed record Unary(string Op, Term Operand) : Term
    {
        public override double Eval(Func<string, double> get, Budget budget)
        {
            budget.Spend();
            double x = Operand.Eval(get, budget);
            return Op switch { "-" => -x, "!" => x == 0 ? 1 : 0, _ => x };
        }
    }
    private sealed record Binary(string Op, Term Left, Term Right) : Term
    {
        public override double Eval(Func<string, double> get, Budget budget)
        {
            budget.Spend();
            double a = Left.Eval(get, budget);
            if (Op == "&&" && a == 0) return 0;
            if (Op == "||" && a != 0) return 1;
            double b = Right.Eval(get, budget);
            return Finite(Op switch
            {
                "+" => a+b, "-" => a-b, "*" => a*b, "/" => a/b, "%" => a%b, "^" => Math.Pow(a,b),
                "<" => a<b?1:0, ">" => a>b?1:0, "<=" => a<=b?1:0, ">=" => a>=b?1:0,
                "==" => a==b?1:0, "!=" => a!=b?1:0, "&&" or "||" => b!=0?1:0,
                _ => throw new InvalidOperationException("Unknown operator")
            });
        }
    }
    private sealed record Call(string Name, Term[] Args) : Term
    {
        public override double Eval(Func<string, double> get, Budget budget)
        {
            budget.Spend();
            // Conditional expressions must not evaluate an unused singular branch.
            if (Name == "if") return Args[0].Eval(get,budget)!=0 ? Args[1].Eval(get,budget) : Args[2].Eval(get,budget);
            if(Name is "ik_base" or "ik_joint")
            {
                var p=Args.Select(arg=>arg.Eval(get,budget)).ToArray();
                return SolveIk(p[0],p[1],p[2],p[3],p[4],Name=="ik_base");
            }
            double a = Args[0].Eval(get,budget), b = Args.Length > 1 ? Args[1].Eval(get,budget) : 0,
                c = Args.Length > 2 ? Args[2].Eval(get,budget) : 0;
            return Finite(Name switch
            {
                "sin" => Math.Sin(a), "cos" => Math.Cos(a), "tan" => Math.Tan(a),
                "asin" => Math.Asin(a), "acos" => Math.Acos(a), "atan" => Math.Atan(a),
                "atan2" => Math.Atan2(a,b), "sqrt" => Math.Sqrt(a), "abs" => Math.Abs(a),
                "exp" => Math.Exp(a), "ln" => Math.Log(a), "log" => Math.Log10(a),
                "floor" => Math.Floor(a), "ceil" => Math.Ceiling(a), "round" => Math.Round(a),
                "sign" => Math.Sign(a), "min" => Math.Min(a,b), "max" => Math.Max(a,b),
                "pow" => Math.Pow(a,b), "clamp" => Math.Clamp(a,b,c),
                "lerp" => a+(b-a)*c, "hypot" => Math.Sqrt(a*a+b*b),
                // A stateless seeded function: same arguments, same sample regardless of seeking.
                "random" => RandomUnit(a,b),
                _ => throw new InvalidOperationException("Unknown function")
            });
        }
    }

    // Local planar links lie along +X at zero rotation. Clamp unreachable
    // targets to the nearest reachable distance instead of generating NaNs.
    private static double SolveIk(double dx,double dy,double l1,double l2,double bend,bool shoulder)
    {
        if(l1<=0||l2<=0||l1>1e6||l2>1e6)throw new ArithmeticException("IK link lengths must be positive and bounded");
        double radius=Math.Sqrt(dx*dx+dy*dy);
        double r=Math.Clamp(radius,Math.Abs(l1-l2),l1+l2);
        double elbow=Math.Acos(Math.Clamp((r*r-l1*l1-l2*l2)/(2*l1*l2),-1,1))*(bend<0?-1:1);
        double angle=shoulder?Math.Atan2(dy,dx)-Math.Atan2(l2*Math.Sin(elbow),l1+l2*Math.Cos(elbow)):elbow;
        return Finite(angle*180/Math.PI);
    }
    private static double RandomUnit(double seed, double index)
    {
        unchecked
        {
            ulong h = (ulong)BitConverter.DoubleToInt64Bits(seed) ^ ((ulong)BitConverter.DoubleToInt64Bits(index)*0x9E3779B97F4A7C15UL);
            h ^= h >> 30; h *= 0xBF58476D1CE4E5B9UL;
            h ^= h >> 27; h *= 0x94D049BB133111EBUL; h ^= h >> 31;
            return (h >> 11) * (1.0 / 9007199254740992.0);
        }
    }
    public static readonly IReadOnlyDictionary<string, int> Functions = new Dictionary<string,int>(StringComparer.Ordinal)
    {
        ["sin"]=1,["cos"]=1,["tan"]=1,["asin"]=1,["acos"]=1,["atan"]=1,["atan2"]=2,
        ["sqrt"]=1,["abs"]=1,["exp"]=1,["ln"]=1,["log"]=1,["floor"]=1,["ceil"]=1,["round"]=1,
        ["sign"]=1,["min"]=2,["max"]=2,["pow"]=2,["clamp"]=3,["lerp"]=3,["hypot"]=2,["if"]=3,["random"]=2,["ik_base"]=5,["ik_joint"]=5
    };
    private static double Finite(double value)
    {
        if (!double.IsFinite(value) || Math.Abs(value)>1e15) throw new ArithmeticException("Nonfinite or excessive numeric result");
        return value;
    }
    public double Evaluate(Func<string,double> get, Budget budget) => Finite(_root.Eval(get,budget));
    public static AnimationExpression Parse(string source)
    {
        if (source.Length is 0 or > 512) throw new FormatException("Expression length must be 1–512");
        var parser = new Parser(source);
        Term root = parser.Read(0,0);
        if (parser.Peek != "") throw new FormatException("Unexpected token: " + parser.Peek);
        return new AnimationExpression(root,parser.References);
    }

    private sealed class Parser
    {
        private static readonly Regex Token = new(@"\G\s*(?:(?<n>(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?)|(?<id>[A-Za-z_][A-Za-z0-9_]*(?:\.[A-Za-z_][A-Za-z0-9_]*)?)|(?<op><=|>=|==|!=|&&|\|\||[+\-*/%^(),!<>]))", RegexOptions.CultureInvariant);
        private readonly List<string> _tokens = new();
        private int _index;
        internal HashSet<string> References { get; } = new(StringComparer.Ordinal);
        internal string Peek => _index<_tokens.Count ? _tokens[_index] : "";
        internal Parser(string source)
        {
            int at=0;
            while(at<source.Length)
            {
                if (string.IsNullOrWhiteSpace(source[at..])) break;
                var m=Token.Match(source,at);
                if(!m.Success) throw new FormatException("Invalid expression token at column "+(at+1));
                _tokens.Add(m.Value.Trim()); at+=m.Length;
                if(_tokens.Count>160) throw new FormatException("Expression token budget exceeded");
            }
        }
        private string Take() { if(Peek=="") throw new FormatException("Unexpected end of expression"); return _tokens[_index++]; }
        private void Expect(string token) { if(Take()!=token) throw new FormatException("Expected "+token); }
        private static int Precedence(string op)=>op switch
        {
            "||"=>1,"&&"=>2,"==" or "!="=>3,"<" or ">" or "<=" or ">="=>4,
            "+" or "-"=>5,"*" or "/" or "%"=>6,"^"=>7,_=>-1
        };
        internal Term Read(int minimum,int depth)
        {
            if(depth>24) throw new FormatException("Expression nesting budget exceeded");
            string token=Take(); Term left;
            if(token is "-" or "+" or "!") left=new Unary(token,Read(7,depth+1));
            else if(token=="(") { left=Read(0,depth+1); Expect(")"); }
            else if(double.TryParse(token,NumberStyles.Float,CultureInfo.InvariantCulture,out double n)) left=new Literal(Finite(n));
            else if(token=="pi") left=new Literal(Math.PI);
            else if(token=="tau") left=new Literal(Math.Tau);
            else if(token=="e") left=new Literal(Math.E);
            else if(token=="true" || token=="false") left=new Literal(token=="true"?1:0);
            else if(char.IsLetter(token[0]) || token[0]=='_')
            {
                if(Peek=="(")
                {
                    if(!Functions.TryGetValue(token,out int arity)) throw new FormatException("Unknown function "+token);
                    Take(); var args=new List<Term>();
                    if(Peek!=")") { do { args.Add(Read(0,depth+1)); if(Peek!=",") break; Take(); } while(true); }
                    Expect(")");
                    if(args.Count!=arity) throw new FormatException(token+" requires "+arity+" arguments");
                    left=new Call(token,args.ToArray());
                }
                else { References.Add(token); left=new Reference(token); }
            }
            else throw new FormatException("Unexpected token "+token);
            while(Precedence(Peek)>=minimum)
            {
                string op=Take(); int precedence=Precedence(op);
                left=new Binary(op,left,Read(precedence+(op=="^"?0:1),depth+1));
            }
            return left;
        }
    }
}
