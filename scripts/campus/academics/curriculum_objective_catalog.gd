extends RefCounted
## Source-reviewed educational objectives. Each row describes an educational
## subject with a first-principles explanation and, where relevant, its
## mathematical relationships. These are not a schedule of teaching methods.
const WEEKS := {
 "ELM253": [
  [
   [
    "quantities",
    "Electrical quantities and measurement",
    "Voltage tells how much energy each coulomb of charge gains or loses between two points, measured in volts (V). Current tells how much charge passes a point each second, measured in amperes (A). Resistance describes how strongly a component opposes current, measured in ohms (Ω). An instrument compares a physical quantity with a defined unit. For a purely resistive AC load, RMS quantities describe equivalent heating."
   ],
   [
    "nodes",
    "Circuit nodes and current paths",
    "A node is a set of points joined by ideal conductors at the same potential. Series components lie in one current path; parallel components share both end nodes. Sketch the source, return and resistor before deciding where to measure. A crossing of drawn lines is not automatically a connection."
   ],
   [
    "meters",
    "Voltmeters, ammeters and safe connection",
    "A voltmeter compares two node potentials and has high input resistance so it draws little current. An ammeter measures the current through its own low-resistance path, so it must be inserted in series with the branch. A meter connected in the wrong mode can change the circuit or create a short. Isolate power and reduce variable output to zero before changing leads."
   ],
   [
    "range",
    "Measurement range, resolution and accuracy",
    "A range must safely exceed the predicted magnitude. Resolution is the smallest distinguishable reading step; accuracy describes closeness to the actual value. A smaller suitable range can improve resolution without overloading the instrument. Measurements may differ from predictions because of tolerance, finite meter resistance and reading resolution."
   ],
   [
    "predict",
    "Predicting current, power and parallel load",
    "An ohmic resistor has a constant voltage-to-current ratio at fixed temperature. Parallel branches see the same voltage; adding another positive resistance creates another current path, increasing total current and reducing equivalent resistance.",
    "Ohm's law V = IR follows by defining R = V/I; I = V/R. V is in volts, I in amperes and R in ohms. Since voltage is joules per coulomb and current coulombs per second, P = VI is joules per second (watts) for DC or a purely resistive sinusoidal AC load with RMS values. Adding branch currents gives 1/Req = 1/R1 + 1/R2 for two resistors in parallel."
   ]
  ],
  [
   [
    "wave",
    "Periodic alternating waveforms",
    "Alternating voltage changes polarity over time. A sinusoid can be pictured as the height of a point rotating around a circle. One complete repeat is a cycle; a positive or negative instantaneous voltage is not its RMS value.",
    "Period T is seconds per cycle and frequency f is cycles per second in hertz: f = 1/T. For a sine wave Vrms = Vpeak/√2 because the mean squared sine is one half; RMS measures equivalent heating, not average signed voltage."
   ],
   [
    "phase",
    "Phase and the rotating reference",
    "Phase measures how far a wave has advanced in a cycle compared with a named reference. A phasor records magnitude and starting angle for a fixed frequency. A complete turn is 360 degrees or 2π radians."
   ],
   [
    "phasors",
    "Rectangular and polar phasor arithmetic",
    "Draw real and imaginary axes and project the arrow onto them. Add the rectangular components of same-frequency phasors, not the magnitudes.",
    "For a + jb, magnitude is √(a² + b²) by the distance formula; angle is atan2(b,a) with the correct quadrant. The real and imaginary components are magnitude times cosine and sine of the angle."
   ]
  ],
  [
   [
    "current",
    "Alternating current and resistive behavior",
    "Review voltage, current, frequency and phase. In an ideal resistor voltage and current are proportional at each instant and in phase. Series elements share one current; phasor voltages must be added with their directions.",
    "V = IR for an ohmic resistor. Resistance R is in ohms; use the same RMS convention for all phasors."
   ],
   [
    "capacitor",
    "Capacitors and electric-field storage",
    "A capacitor has two conducting surfaces separated by insulation. Separating charge creates an electric field and stores energy. Capacitance tells how much charge is separated per volt; finite current takes time to change capacitor voltage. Capacitors are used for energy storage, filtering and reactive compensation.",
    "Q = CV, where Q is charge in coulombs, C capacitance in farads and V voltage in volts. Current is rate of change of charge, so i = C dv/dt. In a sinusoid, current leads voltage by a quarter-cycle."
   ],
   [
    "inductor",
    "Inductors and magnetic-field storage",
    "A current through a coil makes a magnetic field. Changing the field induces a voltage opposing the change, so an ideal inductor's current cannot jump under finite voltage. Inductors store energy and are useful in filtering and magnetic devices.",
    "v = L di/dt, where L is inductance in henrys and di/dt is current change per second. In sinusoidal steady state inductor voltage leads current by a quarter-cycle."
   ],
   [
    "reactance",
    "Frequency-dependent reactance",
    "Reactive components exchange energy with the source rather than dissipating it in the ideal model. A higher frequency changes current or voltage faster. Reactance measures their opposition in ohms, with opposite signs for inductive and capacitive behavior.",
    "For sinusoids, differentiating multiplies amplitude by ω = 2πf. Therefore XL = 2πfL and XC = 1/(2πfC); f is hertz, L henrys, C farads. Inductors oppose high frequency more; capacitors oppose it less."
   ],
   [
    "impedance",
    "Series impedance, phase and power",
    "Combine the resistive part on the real axis and signed reactance on the imaginary axis. With current as reference, component voltages are phasors; do not add RMS magnitudes arithmetically.",
    "Z = R + j(XL − XC); |Z| = √(R² + (XL − XC)²); I = V/Z. The impedance angle is atan2(XL − XC,R). Real power P = I²R, reactive power Q = I²(XL − XC), and power factor PF = R/|Z| for this series model."
   ]
  ],
  [
   [
    "parallel",
    "Common voltage and branch current",
    "In parallel, each branch spans the same source and return nodes, so its voltage is identical. Resistor current is in phase, ideal inductor current lags and capacitor current leads. Sum currents as vectors at the junction.",
    "With voltage as reference IR = V/R, IL = −jV/XL, IC = +jV/XC."
   ],
   [
    "admittance",
    "Admittance and equivalent impedance",
    "Admittance tells current per applied AC voltage and is measured in siemens. It is the reciprocal of impedance. Kirchhoff's current law is why parallel admittances add, including their complex signs.",
    "Y = 1/Z; Itotal = V(Y1 + Y2 + …), so Ytotal = ΣY and Ztotal = 1/Ytotal."
   ],
   [
    "power",
    "Real and reactive branch power",
    "An ideal resistor transfers electrical energy into heat; inductors and capacitors exchange stored energy with the source. With the usual load sign convention inductive reactive power is positive and capacitive reactive power negative. Real coils also dissipate power.",
    "P = V²/R for the resistive branch. Q = V²/XL − V²/XC when both reactive branches are present. Use RMS voltage, watts for P and vars for Q."
   ]
  ],
  [
   [
    "topology",
    "Recognizing valid series and parallel sections",
    "Draw the actual nodes and current paths. A series section has one shared current; a parallel group has common ends. Equivalent networks preserve the port voltage-current relationship, not all internal quantities."
   ],
   [
    "reduce",
    "Reducing a complex AC network",
    "Replace a valid parallel group with its equivalent impedance using reciprocal admittance, then add a true series impedance. Capacitive and inductive signs matter.",
    "Yp = Σ(1/Zk); Zp = 1/Yp; Ztotal = Zseries + Zp. I = V/Ztotal uses the complete complex impedance, not a sum of magnitudes."
   ],
   [
    "recover",
    "Recovering branch quantities and checking laws",
    "Undo the reductions in reverse order. The current through the series part gives the parallel voltage, and that voltage gives each branch current. Verify signed phasor KCL and KVL and compare real power.",
    "Vp = I Zp; Ik = Vp/Zk; P = |I|² Re(Ztotal)."
   ]
  ],
  [
   [
    "three-phase",
    "Three phase sources and connections",
    "Three balanced sinusoidal phases have equal magnitude and angles separated by 120 degrees. Wye connects phase returns to a common point; delta connects branches end to end. Distinguish line and phase quantities."
   ],
   [
    "line",
    "Line and phase relationships",
    "In wye a line voltage is the difference between two phase voltages. The geometry of two equal phasors 120 degrees apart gives the √3 factor. In delta the analogous difference occurs between branch currents.",
    "Balanced wye: VL = √3 Vphase and IL = Iphase. Balanced delta: VL = Vphase and IL = √3 Iphase. In an unbalanced network use actual signed phasors, not these balanced shortcuts."
   ],
   [
    "power",
    "Three phase power and measurement",
    "Each balanced branch contributes the same complex power. Add all three phase powers. A wattmeter has a current path and a voltage measurement; signed readings matter, including a negative reading in the two-wattmeter method.",
    "For a balanced sinusoidal load |S| = √3 VL IL, P = |S| cos(φ) and Q = |S| sin(φ). Units are VA, W and var. Unbalanced Stotal = Σ(Vphase × conjugate(Iphase))."
   ]
  ],
  [
   [
    "factor",
    "Power factor and source loading",
    "Real power is useful average energy transfer; reactive power is reversible energy exchange. Apparent power measures the RMS voltage-current product. A lower power factor means more source current for the same real power at fixed voltage.",
    "PF = P/|S| = cos(φ) for sinusoidal voltage and current. Q = P tan(φ) follows from the power triangle."
   ],
   [
    "compensation",
    "Reactive compensation with capacitors",
    "A capacitor supplies leading reactive current locally to offset inductive demand. It does not ideally change the real load power; the source current falls toward its in-phase component. Overcorrection can make the load leading.",
    "Qc = P(tan(φold) − tan(φtarget)). For a capacitor |Q| = ω C V², where ω = 2πf, C is farads and V is its RMS voltage."
   ],
   [
    "connection",
    "Per-phase sizing and verification",
    "Divide total compensation by three for equal branches. Use the actual phase voltage across each capacitor: wye and delta do not have the same capacitor voltage. Compare predicted line current and power factor before and after; isolate power before rewiring."
   ]
  ],
  [
   [
    "field",
    "Rotating magnetic field and motor action",
    "Three phase currents make a rotating stator magnetic field. Relative motion induces rotor currents; their interaction with the field produces torque. With no relative motion an ideal induction rotor would have no induced rotor current."
   ],
   [
    "speed",
    "Synchronous speed and slip",
    "Each pole pair corresponds to an electrical cycle per mechanical revolution. The rotor normally turns below synchronous speed; increasing load increases slip.",
    "ns = 120 f/p in revolutions per minute, f in hertz and p the pole count. Slip s = (ns − nr)/ns, where nr is rotor speed."
   ],
   [
    "shaft",
    "Torque, shaft power and efficiency",
    "Torque is turning effect in newton-metres. Work is torque times angular displacement; mechanical power is work per second. Use actual rotor speed for shaft output, not synchronous speed.",
    "ω = 2πnr/60 in radians per second; Pshaft = Tω in watts. Efficiency η = Pout/Pin, or multiply by 100 for percent."
   ]
  ],
  [
   [
    "flux",
    "Transformer operation and linked flux",
    "An alternating primary current creates changing magnetic flux through the core. The flux links secondary turns and induces voltage. A transformer transfers energy magnetically; a steady DC voltage does not produce a sustained secondary emf."
   ],
   [
    "ratio",
    "Turns, voltage and current ratios",
    "In the ideal model each winding turn links the same changing flux, giving the same voltage per turn. A tap changes the linked turn count. Power conservation sets the inverse current ratio; frequency does not change.",
    "a = Np/Ns = Vp/Vs, Ip = Is/a for ideal magnitudes. Ideal Vp Ip = Vs Is."
   ],
   [
    "load",
    "Reflected load and practical measurement",
    "A secondary resistance draws current and appears as a different effective resistance at the primary. The ideal relationship follows by dividing transformed voltage by transformed current. Use correct winding ratings and never short the winding.",
    "Rprimary = a² Rsecondary. Compare measured tap ratios against predicted voltage ratio."
   ]
  ],
  [
   [
    "switching",
    "Converting DC to AC by switching",
    "An inverter reverses the load polarity by choosing different switch paths. Trace one diagonal conducting path and its opposite. The output can be a square or pulse-width-modulated waveform; it is not automatically sinusoidal."
   ],
   [
    "safety",
    "Switch legs, diodes and dead time",
    "Each bridge leg has an upper and lower switch. Turning both on together shorts the DC link. Dead time separates turn-off and turn-on; feedback diodes provide a path for reactive load current. The simulator does not model inverter PWM waveforms directly."
   ],
   [
    "rms",
    "Waveform RMS and duty cycle",
    "RMS is the square root of the mean squared voltage, which explains heating in a resistor. A bipolar square wave of magnitude Vdc has constant squared voltage regardless of sign; a sine wave has a different mean square.",
    "For an ideal bipolar square wave Vrms = Vdc in magnitude. For a sine wave Vrms = Vpeak/√2; do not apply that shortcut to an arbitrary PWM waveform."
   ]
  ],
  [
   [
    "flux",
    "Magnetic fields, flux and density",
    "Magnetic flux measures field passing through a surface. A tilted surface intercepts less perpendicular flux. Flux is in webers, flux density in teslas and area in square metres.",
    "For uniform perpendicular field B = Φ/A. Magnetomotive force NI uses turn count N and current I in amperes, giving ampere-turns."
   ],
   [
    "induction",
    "Electromagnetic induction and Lenz's law",
    "Changing linked flux through a coil induces a voltage. More turns or faster change increases its magnitude. The induced polarity opposes the change producing it, rather than opposing flux regardless of direction.",
    "Faraday's law e = −N dΦ/dt; average induced voltage over a time interval is −N ΔΦ/Δt. Convert flux to webers and time to seconds."
   ],
   [
    "applications",
    "Magnetic devices and model limits",
    "Coils, cores, transformers and motors illustrate flux linkage and induced effects. The visible cores are conceptual illustrations; the game does not calculate a spatial magnetic field. Distinguish magnetic flux, flux density and induced voltage."
   ]
  ]
 ],
 "ETY155": [
  [
   [
    "quantities",
    "Charge, voltage, current and resistance",
    "A complete conducting path allows steady current. Voltage is energy per unit charge between two points, current is charge flow per second and resistance describes how a component opposes current. Their units are volts, amperes and ohms."
   ],
   [
    "ohm",
    "Ohm's law and engineering units",
    "A resistor at constant temperature has a proportional voltage-current relationship. Prefixes change the written scale, not the physical quantity.",
    "V = IR follows from R = V/I; I = V/R. Convert kilo-ohms to ohms, milliamperes to amperes, and label the sign and unit."
   ],
   [
    "measure",
    "Nodes, meter connections and safe measurement",
    "A voltmeter measures the potential difference across two nodes with high resistance. An ammeter must be in the branch carrying the current and has low resistance. Switch off before rewiring and choose a suitable range."
   ]
  ],
  [
   [
    "bands",
    "Resistance color codes and place value",
    "Color bands encode digits, a power-of-ten multiplier and permitted variation. Four-band resistors use two significant digits; five-band use three. The multiplier scales the digits, not the tolerance.",
    "Rnom = digits × 10^multiplier, in ohms."
   ],
   [
    "tolerance",
    "Nominal value and tolerance interval",
    "The printed value is nominal; a permitted variation is a fraction of it. A different measurement within the interval is not necessarily a faulty component.",
    "Rmin = Rnom(1−t), Rmax = Rnom(1+t), with dimensionless tolerance t. Convert percent to a fraction before multiplying."
   ]
  ],
  [
   [
    "track",
    "Potentiometer track, wiper and nodes",
    "A potentiometer is a resistive track with two ends and a movable contact. The wiper divides the track into two segments. Breadboard nodes are defined by conducting strips, not holes that merely look nearby."
   ],
   [
    "ratio",
    "Wiper resistance and voltage division",
    "For a uniform track, a fraction x of its length has the same fraction of its resistance. The two pieces share current if no external wiper current flows; a connected load changes the division.",
    "RAW = x RAB; RWB = (1−x) RAB; RAW + RWB = RAB. With no wiper load VWB = VAB RWB/RAB under the stated convention."
   ]
  ],
  [
   [
    "series",
    "One series path and voltage drops",
    "In one steady series path charge cannot accumulate between components, so current is identical throughout. Choose reference current direction and voltage polarities before solving."
   ],
   [
    "kvl",
    "Kirchhoff voltage law and resistance addition",
    "The signed potential changes around a closed loop sum to zero because the final point equals the starting point. Substituting Ohm's law yields the series equivalent.",
    "Vs − ΣVk = 0; Vk = I Rk; Req = ΣR; I = Vs/Req."
   ],
   [
    "divider",
    "Voltage divider and predictions",
    "With shared current, the fraction of the total voltage on each resistor is its fraction of total resistance. Adding a positive series resistance reduces current for a fixed source.",
    "Vk = Vs Rk/Req. Check that signed drops add to the source."
   ]
  ],
  [
   [
    "parallel",
    "Nodes and shared voltage",
    "Parallel branches must share both endpoints. Since each spans the same two potentials, each has the same voltage, but branch currents depend on their resistances."
   ],
   [
    "kcl",
    "Kirchhoff current law and conductance",
    "At a steady junction, charge does not accumulate, so incoming current equals outgoing current. Conductance is current per volt, measured in siemens. Adding branches adds conductance.",
    "Ik = V/Rk; Itotal = ΣIk = VΣ(1/Rk); 1/Req = Σ(1/Rk). The product-over-sum shortcut works for exactly two resistors."
   ],
   [
    "branch",
    "Current division and total resistance",
    "A lower-resistance branch carries more current at the same voltage. Adding a positive parallel resistance reduces equivalent resistance. Compare the predicted sum with a meter before the split."
   ]
  ],
  [
   [
    "topology",
    "Identifying mixed network sections",
    "Use the actual nodes to identify common voltage and common current sections. Reducing an equivalent section preserves its behavior at its endpoints, not all branch quantities."
   ],
   [
    "reduce",
    "Equivalent resistance and source current",
    "Replace the valid parallel group with Rp; add the true series part Rs. Find the common source current first.",
    "Rp = 1/Σ(1/Rbranch); Req = Rs + Rp; Itotal = Vs/Req."
   ],
   [
    "recover",
    "Recovering branch voltage and current",
    "The parallel group's voltage is its equivalent resistance times the source current. Every branch shares that voltage; check the sum of branch currents and loop voltage.",
    "Vp = Vs Rp/Req; Ik = Vp/Rk."
   ]
  ],
  [
   [
    "power",
    "Energy, power and resistor ratings",
    "Power is energy transferred per time. A resistor dissipates positive power under the passive sign convention. Its power rating is a permitted operating limit, not what it always consumes.",
    "P = VI because energy per charge times charge per time is energy per time. Substitute V = IR to obtain P = I²R and P = V²/R; energy E = Pt for constant power. Units are W and J."
   ],
   [
    "efficiency",
    "Useful energy, losses and efficiency",
    "The useful output is part of total input; losses account for the rest in the model. Compare powers in the same units. Keep voltage and power ratings in view.",
    "η = Pout/Pin, or 100η percent."
   ]
  ],
  [
   [
    "reference",
    "Node potentials and signed voltage",
    "Ground defines the zero reference, not zero voltage everywhere. Voltage is measured between two points, and reversing the reference order reverses its sign.",
    "Vab = Va − Vb, in volts."
   ],
   [
    "sources",
    "Combining sources and loop polarities",
    "Ideal voltage sources combine in series only when topology allows; add their signed potential changes. Ideal current sources can combine in parallel when the nodes match. Use consistent reference directions.",
    "Σloop V = 0; Vs,eq = signed ΣVs."
   ]
  ],
  [
   [
    "linear",
    "Linearity and source contributions",
    "In a linear circuit the signed voltage or current response to several independent sources equals the sum of responses to each alone. Scaling or adding inputs scales or adds responses."
   ],
   [
    "deactivate",
    "Source deactivation and sign conventions",
    "Set ideal independent voltage sources to zero by a short, and current sources to zero by an open; retain internal resistances and dependent sources. This is a mathematical model, not an instruction to short live equipment."
   ],
   [
    "sum",
    "Recombining responses and power",
    "Combine signed contributions with the same reference. Power cannot be superposed because squaring the total introduces cross terms.",
    "Vtotal = ΣVk; Itotal = ΣIk. Compute P from the final V and I."
   ]
  ],
  [
   [
    "port",
    "Port behavior and open-circuit voltage",
    "A two-terminal port is where the load connects. A linear network's open-circuit voltage is its intercept with zero load current. The equivalent models the external behavior."
   ],
   [
    "resistance",
    "Thévenin resistance and load line",
    "The port voltage falls by current times Thévenin resistance. Find Rth with independent sources deactivated or a test source as appropriate; dependent sources remain active.",
    "Vload = Vth − Iload Rth. With Vload = Iload RL, Iload = Vth/(Rth+RL); Vload = Vth RL/(Rth+RL)."
   ]
  ],
  [
   [
    "load",
    "Load power as a function of resistance",
    "A light load draws little current; a very low resistance receives little voltage. For a fixed positive Thévenin resistance a middle value maximizes transferred power.",
    "PL = Vth² RL/(Rth+RL)² follows by substituting Iload into I²RL."
   ],
   [
    "optimum",
    "Deriving maximum power and efficiency tradeoff",
    "The square (Rth−RL)² is nonnegative, so (Rth+RL)² ≥ 4RthRL. The maximum occurs when the two positive resistances are equal.",
    "RL,opt = Rth; Pmax = Vth²/(4Rth). At equality source and load dissipate equal power; maximum power is not maximum efficiency."
   ]
  ],
  [
   [
    "norton",
    "Norton equivalent and current division",
    "An ideal current source in parallel with resistance models the same linear port as a voltage source in series. Its short-circuit current and open-circuit voltage define external behavior."
   ],
   [
    "convert",
    "Deriving source conversion",
    "Compare the Norton port equation with the Thévenin load line using the same current direction and polarity. The two resistances are equal, but internal currents need not be.",
    "Iload = In − Vload/Rn; Vload = In Rn − Iload Rn. Hence Vth = In Rn, In = Vth/Rth and Rn = Rth."
   ]
  ]
 ],
 "DGS266": [
  [
   [
    "logic",
    "Logic levels and timing diagrams",
    "Digital states are represented by allowed voltage ranges, not exact universal voltages. A timing diagram puts time on the horizontal axis so transitions, high and low states can be compared."
   ],
   [
    "period",
    "Period, frequency and duty cycle",
    "One complete repeat is a cycle. Period is time per cycle and frequency is cycles per second. Duty cycle is the fraction of that cycle spent high.",
    "T = 1/f, f in hertz and T in seconds; duty cycle D = thigh/T, or 100D percent. Frequency alone does not determine duty cycle."
   ]
  ],
  [
   [
    "bits",
    "Binary digits and place value",
    "A bit is zero or one. Each position is worth twice the position to its right, starting with one. Add weights for the positions containing one."
   ],
   [
    "hex",
    "Hexadecimal, decimal and BCD",
    "Four bits encode sixteen combinations, corresponding to hexadecimal 0 through F. BCD encodes each decimal digit separately, not the ordinary binary representation of a multi-digit decimal number."
   ]
  ],
  [
   [
    "gates",
    "Logic gates and Boolean operations",
    "A gate transforms input states by a rule. NOT reverses; AND needs all high; OR needs at least one high. NAND and NOR complement AND and OR; two-input XOR is high when inputs differ."
   ],
   [
    "truth",
    "Truth tables and exhaustive checking",
    "A truth table lists every possible input combination and the resulting output. With n binary inputs there are 2^n combinations because each independent position has two choices. Compare predicted and observed outputs."
   ]
  ],
  [
   [
    "equivalence",
    "Boolean identities and truth equivalence",
    "An expression is equivalent when it gives the same result on every input. Complement and identity rules let us remove redundant terms."
   ],
   [
    "demorgan",
    "De Morgan and simplification",
    "NOT(A AND B) = (NOT A) OR (NOT B); NOT(A OR B) = (NOT A) AND (NOT B). Verify both with input rows. In a Karnaugh map adjacent cells differ in one input bit, so grouping permitted adjacent true cells removes an irrelevant changing variable."
   ]
  ],
  [
   [
    "combinational",
    "Present-input combinational behavior",
    "A combinational circuit has no stored state in its logical model. Trace input values through each intermediate gate toward the output."
   ],
   [
    "verification",
    "Expressions, intermediate nodes and truth tables",
    "Write each intermediate expression in dependency order. Check every input row and locate the first wrong intermediate node rather than inferring the error from the final output alone."
   ]
  ],
  [
   [
    "decode",
    "Decoders and encoded selection",
    "A decoder maps an input code to selected outputs. A seven-segment display has separately controlled segments a through g. Its driver maps a digit code to a visible pattern."
   ],
   [
    "levels",
    "Active-low output and common-anode displays",
    "Active-low means the selected output is low. A common-anode display shares a positive connection; each selected LED segment needs current limiting and a driver path toward a lower voltage. Distinguish the logical pattern from its electrical polarity."
   ]
  ],
  [
   [
    "state",
    "Stored state and sequential logic",
    "A stored state lets output depend on earlier inputs as well as present inputs. A level-sensitive latch follows data while enabled; an edge-triggered flip-flop captures it at a specified edge."
   ],
   [
    "timing",
    "D flip-flop and timing constraints",
    "With asynchronous controls inactive, a positive-edge D flip-flop captures D at the rising edge. Real devices need setup and hold time around that edge. The stated simulator model determines which timing effects it represents."
   ]
  ],
  [
   [
    "plc",
    "PLC scan and inputs to outputs",
    "A programmable logic controller repeatedly reads inputs, executes control logic and updates outputs. An input change need not be reflected until a scan reaches the output update."
   ],
   [
    "interlock",
    "Interlocks and implementation boundaries",
    "An interlock requires several conditions to be met before an output is enabled. A run command AND a safety condition is a simple logical model. A gate-built exercise does not simulate a full PLC or establish a safety-rated system."
   ]
  ]
 ],
 "MTH147": [
  [
   [
    "notation",
    "Decimal place value and scientific notation",
    "Moving a decimal point changes the written coefficient; multiplying by a compensating power of ten preserves the number. Engineering notation groups scales in multiples of three to match SI prefixes.",
    "Scientific form a × 10^n has 1 ≤ |a| < 10. Engineering form a × 10^(3k) has 1 ≤ |a| < 1000. Multiplying powers adds their exponents; dividing subtracts."
   ],
   [
    "precision",
    "SI scaling and significant figures",
    "Exact prefix conversions change units without adding uncertainty. Significant figures express measurement precision: leading zeros are placeholders, written trailing decimal zeros may be significant. Keep intermediate digits and round the final result."
   ]
  ],
  [
   [
    "terms",
    "Terms, distribution and exponents",
    "A term is a signed product of a coefficient and variable powers. Like terms multiply the same variable expression, so add their coefficients. Distribution applies multiplication to each term.",
    "a(b+c)=ab+ac; x^m x^n=x^(m+n); x^m/x^n=x^(m−n) for nonzero x. A negative sign distributes to every term."
   ],
   [
    "polynomials",
    "Polynomial products and division",
    "Expanding multiplies all required pairs of terms, then combines like terms. Polynomial division reverses multiplication while retaining the remainder.",
    "(a+b)²=a²+2ab+b²; (a+b)(a−b)=a²−b². Dividend = divisor × quotient + remainder, whose degree is less than the divisor's."
   ]
  ],
  [
   [
    "equality",
    "Equality, reversible steps and domains",
    "An equation states that two expressions are equal. Applying the same allowed reversible operation to both sides preserves the solution set. Record restrictions before clearing fractions; check candidates in the original."
   ],
   [
    "isolate",
    "Rearranging formulas and substitution",
    "Isolate an unknown by undoing operations in reverse order. A nonzero common denominator clears fractions on the original domain. Symbolic division requires the divisor to be nonzero. Substitute values with consistent units and check the result."
   ]
  ],
  [
   [
    "systems",
    "Simultaneous equations and elimination",
    "A system requires one set of unknown values to satisfy every equation. Substitution uses an equal expression; elimination combines equations to remove a variable. Keep columns and signs consistent."
   ],
   [
    "determinant",
    "Determinants and Cramer's rule",
    "Eliminating y from ax+by=e and cx+dy=f gives (ad−bc)x=ed−bf. The determinant controls unique invertibility. Use alternating cofactor signs for a 3×3 determinant.",
    "det(A)=ad−bc in 2×2; x_i=det(A_i)/det(A) when det(A) ≠ 0."
   ],
   [
    "singular",
    "Singular systems and checking solutions",
    "A zero determinant alone does not distinguish no solution from infinitely many. Compare ranks of A and the augmented matrix; verify every candidate in the original equations."
   ]
  ],
  [
   [
    "factor",
    "Factoring and product patterns",
    "Factoring reverses expansion. Find a greatest common factor, group terms when useful, and multiply factors back to check. Whether a factor is reducible depends on the requested coefficient domain.",
    "A²−B²=(A−B)(A+B); A³±B³=(A±B)(A²∓AB+B²)."
   ],
   [
    "binomial",
    "Pascal's triangle and binomial coefficients",
    "Multiplying n identical binomial factors gives a term for every choice of which factors supply B. The coefficient counts the choices; term positions start at one but k starts at zero.",
    "C(n,k)=n!/[k!(n−k)!]; term k+1 is C(n,k)A^(n−k)B^k. Factorial n! multiplies positive integers through n; 0!=1."
   ]
  ],
  [
   [
    "domain",
    "Rational expressions and original restrictions",
    "A fraction represents division and its denominator cannot be zero. Equivalent fractions multiply numerator and denominator by the same nonzero factor. Cancel factors, not added terms."
   ],
   [
    "operations",
    "Common denominators and rational equations",
    "Use a common denominator for addition or subtraction. Divide by a fraction by multiplying by its reciprocal after excluding zeros in the divisor. After clearing denominators, substitute candidates into the original equation to preserve holes in the domain."
   ]
  ],
  [
   [
    "roots",
    "Roots, exponents and signs",
    "An nth root reverses the nth power. Even real roots require nonnegative radicands and the principal square root is nonnegative; odd roots allow negative radicands.",
    "√(x²)=|x|, not generally x. Rational exponents describe roots and powers on their permitted domain. Extract perfect powers and combine only like radicals."
   ],
   [
    "methods",
    "Conjugates, rationalization and radical equations",
    "Conjugate multiplication removes middle terms, explaining rationalizing a binomial radical denominator. Squaring can introduce extra solutions because equal squares need not have equal signed expressions. Check candidates in the original unsquared equation."
   ]
  ],
  [
   [
    "ratios",
    "Triangle ratios, angles and quadrants",
    "Similar right triangles have the same length ratios for a fixed angle. The unit circle extends these ratios to every quadrant, including signs.",
    "sin = opposite/hypotenuse, cos = adjacent/hypotenuse, tan = opposite/adjacent. sec = 1/cos, csc = 1/sin and cot = cos/sin where denominators are nonzero."
   ],
   [
    "identities",
    "Identities and complete angle sets",
    "The unit circle has radius one, so the distance formula relates sine and cosine. An inverse trig function returns a principal value, not every angle.",
    "sin²θ + cos²θ = 1. Keep the original domain and include every branch and full turn in the requested interval."
   ],
   [
    "triangles",
    "Sine law, cosine law and ambiguous triangles",
    "Dropping an altitude equates two descriptions of the same height; perpendicular projections derive the cosine law. Side a is opposite A; the longest side faces the largest angle.",
    "a/sin(A)=b/sin(B)=c/sin(C); c²=a²+b²−2ab cos(C). Side-side-angle may allow zero, one or two triangles."
   ]
  ],
  [
   [
    "parameters",
    "Sinusoidal parameters and transformations",
    "A sinusoid repeats about a midline. The signed vertical scale determines reflection and absolute amplitude; the period is one cycle and the horizontal shift has time units.",
    "y = D + A sin(360(t−h)/T) in degrees. Amplitude |A|; maximum D+|A|; minimum D−|A|; f=1/T."
   ],
   [
    "graph",
    "Graphing, critical points and zeros",
    "Quarter-cycle points describe peaks, troughs and midline crossings. A negative A reflects the wave; an offset changes the midline, not amplitude. Different sine and cosine phase forms can describe the same wave.",
    "Zeros satisfy sin(phase)=−D/A for A≠0; some waves never reach zero. Label axes, units and phase."
   ]
  ]
 ],
 "MTH255": [
  [
   [
    "coordinates",
    "Imaginary unit and complex coordinates",
    "A complex number carries perpendicular real and imaginary components. Multiplication by j rotates the pair a quarter-turn; applying it twice reverses direction, so j² = −1. Magnitude is distance, never signed.",
    "j powers repeat every four. For a+jb, r=√(a²+b²)."
   ],
   [
    "representations",
    "Polar form, phase and equivalent angles",
    "Project a vector onto each axis to obtain rectangular components. Use the correct quadrant; a full revolution changes the angle representation but not the vector. Zero has no unique argument.",
    "θ=atan2(b,a); a=r cos(θ), b=r sin(θ); a+jb=r(cos θ+j sin θ)=r exp(jθ). A full turn is 2π radians or 360 degrees."
   ]
  ],
  [
   [
    "arithmetic",
    "Complex arithmetic and conjugates",
    "Add and subtract rectangular coordinates; polar multiplication scales magnitude and rotates phase. Multiplying a complex denominator by its conjugate cancels imaginary cross terms."
   ],
   [
    "powers",
    "De Moivre powers and all roots",
    "Repeating complex multiplication multiplies angles and raises magnitudes. Reversing an integer power requires accounting for every complete turn.",
    "(r exp(jθ))^n = r^n exp(jnθ). For nonzero values, nth roots have magnitude r^(1/n) and angles (θ+2πk)/n, k=0,…,n−1."
   ],
   [
    "impedance",
    "Complex circuit impedance applications",
    "Voltage and current phasors carry magnitude and phase. Resistance is real; inductive and capacitive reactance have opposite imaginary signs. Series impedance adds and parallel admittance adds.",
    "Z=R+jX; I=V/Z; Y=1/Z. XL=2πfL; XC=1/(2πfC); use hertz, henrys and farads."
   ]
  ],
  [
   [
    "standard",
    "Quadratic form and zero product",
    "A quadratic has a nonzero squared term. Solving finds x values that make it zero. Write ax²+bx+c=0, factor when useful and use the zero product property."
   ],
   [
    "square",
    "Completing the square and discriminant",
    "A shifted square makes the equality solvable by square roots. Include both signs and consider the number domain. Completing the square derives the quadratic formula.",
    "x=(−b±√(b²−4ac))/(2a), a≠0. The discriminant b²−4ac determines two distinct real roots, one repeated root or nonreal roots."
   ],
   [
    "verify",
    "Quadratic solution verification",
    "Substitute candidates in the original equation. A quadratic can have no real roots, and complex roots are valid only when allowed by the problem."
   ]
  ],
  [
   [
    "domain",
    "Original domains and irreversible operations",
    "Record every denominator exclusion, radical sign restriction and physical domain first. Clearing or squaring may create extra candidates; a substitution such as u=x² restricts u to nonnegative values for real x."
   ],
   [
    "transforms",
    "Transformations and quadratic systems",
    "Rewrite rational, radical and higher-power expressions as quadratic relationships when possible. Use substitution, division and elimination under their stated conditions. Verify candidates in the original expressions."
   ],
   [
    "extrema",
    "Engineering constraints and quadratic extrema",
    "Completing the square gives vertex form a(x−h)²+k. Its sign determines whether the real vertex is a minimum or maximum, but physical bounds can exclude that point or some roots."
   ]
  ],
  [
   [
    "circle",
    "Unit circle, angle units and related ratios",
    "The circle's coordinates give cosine and sine. Arc length divided by radius defines radians; a full revolution is 2π. Related angles and reciprocal ratios follow from projections and domain restrictions.",
    "sin²θ+cos²θ=1; tan θ=sin θ/cos θ where defined."
   ],
   [
    "sum",
    "Sum, difference, double and half angles",
    "Rotating coordinates through a second angle derives the sine and cosine sum identities. Equal angles derive double-angle rules; rearranging gives half-angle magnitudes, with signs determined by quadrant."
   ],
   [
    "proof",
    "Valid identities and structured proof",
    "An identity holds throughout its common domain. Transform one side by equivalent steps and track nonzero denominators; a numerical check can expose errors but cannot prove a universal identity."
   ]
  ],
  [
   [
    "solutions",
    "Complete trig equation solution sets",
    "Periodic equations repeat each full turn. Sine generally has two angle families; solve for the full argument before restricting the variable to its requested interval."
   ],
   [
    "waves",
    "Waveform parameters and graphing",
    "Amplitude, frequency, phase and offset describe sinusoidal change. The argument is an angle, not a time.",
    "In A sin(ωt+φ), ω is radians per time and φ an angle; T=2π/|ω| for nonzero ω. Shift −φ/ω has time units."
   ],
   [
    "combine",
    "Combining waves, thresholds and timing",
    "Equal-frequency waves combine by adding their sine and cosine coefficients. Solve the full angle equation for each threshold and select all times in the interval. Check graph shape, phase and units."
   ]
  ],
  [
   [
    "growth",
    "Exponential functions and proportional change",
    "Growth or decay changes at a rate proportional to the present amount. A positive initial amount remains positive in a simple exponential; the horizontal asymptote and sign of the exponent matter.",
    "y=A exp(kt), A in output units and k reciprocal time. The product kt must be dimensionless."
   ],
   [
    "inverse",
    "Inverse exponential equations and thresholds",
    "The natural logarithm is the inverse of the exponential. Take logarithms of positive ratios to isolate an exponent; keep domain restrictions and check thresholds.",
    "If y/A>0 and k≠0, t=ln(y/A)/k."
   ],
   [
    "rc",
    "RC time constant and circuit quantities",
    "Combining capacitor current i=C dv/dt with the resistor voltage and Kirchhoff's law makes the rate of voltage change proportional to the remaining difference from its final voltage. A time constant stretches the response.",
    "τ=RC in seconds. For charging toward Vs from V0, v(t)=Vs+(V0−Vs)exp(−t/RC). Label voltage, charge, time and units distinctly."
   ]
  ],
  [
   [
    "definition",
    "Logarithm as an inverse and valid domains",
    "A logarithm asks which exponent gives a positive number. The base must be positive and not one; ln uses base e.",
    "log_b(x)=y means b^y=x. log_b(x)=ln(x)/ln(b)."
   ],
   [
    "laws",
    "Logarithm laws and equation checks",
    "Multiplying powers adds exponents; taking logs derives the product law. Division subtracts, and raising a positive argument to a power multiplies the logarithm. Check all arguments in the original equation after solving."
   ],
   [
    "decibel",
    "Power and voltage ratios in decibels",
    "A decibel is a logarithmic ratio, not an absolute voltage unit. Under equal positive resistive impedances power is proportional to voltage squared, explaining the factor of twenty.",
    "Gain dB=10 log10(Pout/Pin); under equal impedances dB=20 log10(|Vout/Vin|). Invert with the corresponding power of ten."
   ]
  ],
  [
   [
    "center",
    "Data, frequency and measures of center",
    "A frequency table replaces repeated values with their counts. The mean balances values by magnitude; the median uses sorted position and the mode uses frequency.",
    "Mean = Σ(x f)/Σf for a frequency table. Retain all modes tied at the highest frequency."
   ],
   [
    "spread",
    "Quartiles, IQR and interpretation",
    "Quartiles describe sorted position and the interquartile range measures the middle spread. Different legitimate quartile conventions can give different results; follow the specified course convention.",
    "IQR = Q3 − Q1. Use measurement units and distinguish population from sample if calculating variance."
   ]
  ],
  [
   [
    "outcomes",
    "Sample spaces and complements",
    "Probability measures likelihood between zero and one. Specify the experiment and ordered outcomes; dice sums are not equally likely even though individual ordered die pairs are.",
    "For equally likely outcomes P(A)=favorable/total. P(not A)=1−P(A)."
   ],
   [
    "trials",
    "Exactly, at least and repeated trials",
    "Multiply along independent ordered sequences and add disjoint qualifying sequences. Exactly and at least select different outcome sets; a complement is often shorter."
   ],
   [
    "replacement",
    "Cards, conditional counts and review",
    "Without replacement, remaining counts change after each draw, so later probabilities depend on earlier outcomes. With replacement they may be independent. Use the stated sample space and check each count; apply previously taught methods to the comprehensive review."
   ]
  ]
 ]
}

static func for_week(course: String, week: int) -> Array:
	var rows: Array=WEEKS.get(course,[])
	return rows[week-1].duplicate(true) if week>0 and week<=rows.size() else []
