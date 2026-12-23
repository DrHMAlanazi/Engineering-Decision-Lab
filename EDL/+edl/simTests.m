function ok=simTests()
%% Independent numerical and event-semantic checks. Run with edl.simTests().
saved=rng; restore=onCleanup(@()rng(saved)); %#ok<NASGU>
rng(703,'twister');
base=rng;
m.states=struct('a',[0,1],'b',[0,1]);
m.metrics=struct('both','a*b');
m.events=[struct('name','first','clock','fixed','value','2','enabled','1-a','set',struct('a','1')),...
    struct('name','second','clock','fixed','value','5','enabled','1-b','set',struct('b','1'))];
m.duration=6; m=edl.model(m);
for n=[1 2 40]
    o=edl.simulate(m,struct(),n,703,true);
    assert(isequal([o.trace.time],[2 5 6]) && all(abs(o.samples.both-1/6)<1e-12));
    mm=m; mm.warmup=5;
    o=edl.simulate(mm,struct(),n,703,true);
    assert(all(abs(o.samples.both-1)<1e-12));
    mm=m; mm.events(2).value='2';
    o=edl.simulate(mm,struct(),n,703,true);
    assert(isequal([o.trace.time],[2 2 6]) && all(abs(o.samples.both-2/3)<1e-12));
    mm=m; mm.duration=5;
    o=edl.simulate(mm,struct(),n,703,true);
    assert(isequal([o.trace.time],[2 5]) && strcmp(o.trace(2).event,'end') && all(o.samples.both==0));
end
assert(isequal(base,rng));
%% Ten decimal ticks end at 1. The tenth tick must never update the state.
mm=m; mm.duration=1; mm.states.a=[0 9]; mm.metrics.count='a';
mm.events=mm.events(1); mm.events.value='0.1'; mm.events.enabled='1';
mm.events.set.a='a+1';
o=edl.simulate(mm,struct(),12,703,true);
assert(o.work==9*12 && all(abs(o.samples.count-4.5)<1e-12));
assert(strcmp(o.trace(end).event,'end') && isempty(fieldnames(o.diagnostics)));
%% The third 0.1 tick disables a simultaneous 0.3 timer by declaration order.
mm.events(1).enabled='a<3'; mm.events(2)=m.events(2);
mm.events(2).value='0.3'; mm.events(2).enabled='a<3';
o=edl.simulate(mm,struct(),12,703,true);
assert(o.work==3*12 && all(o.samples.both==0) && o.trace(3).after.a==3);
%% The measurement window retains unit mass when warm-up plus duration rounds.
mm.events=mm.events(1); mm.events.enabled='0'; mm.metrics.one='1';
mm.warmup=1e16; mm.duration=3;
o=edl.simulate(mm,struct(),2,703,true);
assert(all(o.samples.one==1) && o.trace(1).weight==1);
%% A timer disabled at time 2 and re-enabled at time 4 must fire at 9, not 5 or 7.
mm=m; mm.duration=10;
mm.events(1).value='2'; mm.events(1).enabled='a<2';
mm.events(1).set.a='a+1'; mm.states.a=[0 2];
mm.events(2).enabled='(a!=1)*(1-b)';
o=edl.simulate(mm,struct(),30,703,true);
assert(isequal([o.trace.time],[2 4 9 10]));
%% Independently integrate (1-exp(-2t))(1-exp(-5t)) from 0 to 6.
mm=m;
for i=1:2, mm.events(i).clock='rate'; end
o=edl.simulate(mm,struct(),10000,13,true);
assert(abs(o.steady.both-1)<1e-12);
reference=1-(1-exp(-12))/12-(1-exp(-30))/30+(1-exp(-42))/42;
assert(abs(o.exact.both-reference)<1e-12 && abs(mean(o.samples.both)-reference)<0.01);
assert(all(abs(sum(o.math.Q,2))<1e-12));
mm.events(1).set=struct('a','1','b','a');
mm.events(2).enabled='a*(1-b)';
o=edl.simulate(mm,struct(),1000,13,true);
assert(o.trace(1).after.a==1 && o.trace(1).after.b==0);
%% Competing exits into two absorbing classes have no unique invariant law.
cc=mm; cc.events(1).set=struct('a','1');
cc.events(1).enabled='(1-a)*(1-b)'; cc.events(2).enabled=cc.events(1).enabled;
cc.metrics=struct('left','a');
[window,steady]=edl.exact(cc,struct());
assert(isempty(fieldnames(steady)));
assert(abs(window.left-(2/7)*(1-(1-exp(-42))/42))<1e-12);
%% Verify that input sampling and trace collection are independent of one another.
m.metrics.first='a';
m.random=struct('delay',{{'uniform',1,3}}); m.events(1).value='delay';
o=edl.simulate(m,struct(),1000,703,true);
p=edl.simulate(m,struct(),1000,703,false);
assert(isequal(p.samples,o.samples) && std(o.samples.first)>0 && isempty(fieldnames(o.exact)));
%% Test periodicity and distinguish terminal reward from time average.
c=edl.model(struct('metrics',struct('uptime','state==0'),'matrix',[0 1;1 0],'steps',3));
o=edl.simulate(c,struct(),1000,703,true);
assert(all(o.samples.uptime==0) && isempty(fieldnames(o.steady)));
assert(max(abs(o.math.piSteady-[.5 .5]))<1e-12);
c.matrix={'1-l','l';.4,.6}; c.constants.l=.1; c.steps=24;
o=edl.simulate(c,struct(),1000,703,true);
assert(abs(o.exact.uptime-(.8+.2*.5^24))<1e-12);
%% Repeated matrix powers must preserve a constant reward at a strict threshold.
c.matrix=[.7 .3;.3 .7]; c.steps=100000; c.metrics.one='1';
[w,~,details]=edl.exact(c,struct());
assert(abs(w.one-1)<4*eps && abs(sum(details.piEnd)-1)<4*eps);
%% Error paths must restore the incoming random generator too.
mm.events(1).value='-1';
rejected=false;
try
    edl.simulate(mm,struct(),1000,703,true);
catch err
    rejected=strcmp(err.identifier,'EDL:Rate');
end
assert(rejected && isequal(base,rng));
for spec={{'normal',5,2},{'weibull',2,3},{'uniform',0,10},{'exp',6,0}}
    [~,d]=edl.sample(spec{1},20000);
    assert(abs(d.mean-d.expected)/d.theoretical_sd<0.05);
    assert(abs(d.sd-d.theoretical_sd)/d.theoretical_sd<0.05);
end
%% The concentrated Weibull standard deviation approaches scale*pi/(shape*sqrt(6)).
[~,d]=edl.sample({'weibull',1e10,1},250);
assert(abs(1e10*d.theoretical_sd-pi/sqrt(6))<1e-8);
%% A constant decimal sample has zero variance. The five-value reference uses t(4).
[ci,sd,h]=edl.interval(repmat(.8,10000,1),.95);
assert(all(ci==.8) && sd==0 && h==0);
[ci,sd,h]=edl.interval(1:5,.95);
assert(abs(ci(1)-3)<1e-13 && abs(sd-sqrt(2.5))<1e-13 && abs(h-1.96324316148)<1e-9);
ok=true;
end
