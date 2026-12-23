function o=CustomODE()
%% Example of a trusted, user-defined MATLAB model. No code is executed from JSON.
%% Select the largest whole-kilohm resistor achieving a terminal voltage target.
m.title='RC charging / external ODE';
m.description='Maximize resistance subject to a minimum terminal voltage.';
m.laws='dV/dt = (Vs - V)/(R C),   V(0) = 0.';
m.units='R in kOhm, C in farads, time in seconds, voltage in volts.';
m.assumptions='Ideal source, ideal linear components, no leakage.';
m.variables.R={1,20,'int'};m.constants=struct('Vs',5,'C',1e-4,'T',1);
m.metrics.voltage='voltage';m.objective='R';m.sense='max';
m.objective2='voltage';m.sense2='max';m.threshold=4;
m.callback=@circuit;
o=edl.solve(m);
limit=-m.constants.T/(1000*m.constants.C*log(1-m.threshold/m.constants.Vs));
assert(o.feasible && o.result.x.R==floor(limit));
fprintf('RC: %g kOhm, %.7g V, continuous upper limit %.7g kOhm.\n',o.result.x.R,o.result.metrics.voltage,limit);
end
function y=circuit(x,c,u)
%% x is the scalar decision struct, c the constants, u the sampled input columns.
%% Use elementwise operations if u contains random input vectors.
opts=odeset('RelTol',1e-9,'AbsTol',1e-11);
[~,v]=ode45(@(~,state)(c.Vs-state)/(1000*x.R*c.C),[0 c.T],0,opts);
y.voltage=v(end);
end
