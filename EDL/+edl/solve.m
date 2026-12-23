function o=solve(src,action)
%% A single entry point for evaluation, search, scenario comparison and robustness.
if nargin<1,src=1;end
if nargin<2,action='optimize';end
m=edl.model(src); t=tic;
if strcmp(action,'compare'),o=edl.compare(m);return;end
if strcmp(action,'noise'),o=edl.noise(m);return;end
o=struct('model',m,'action',action,'version',version,'search',struct(),'candidate',struct());
switch action
    case 'optimize'
        [candidate,info]=edl.optimize(m);
        x=candidate.x;o.search=info;o.candidate=candidate;
    case 'evaluate'
        x=m.baseline;
    otherwise,error('EDL:Action','Use optimize, evaluate, noise or compare.');
end
%% For adaptive plans use a separate pilot, then a fresh fixed-size sample.
isRandom=~isempty(m.events)||~isempty(m.matrix)||~isempty(fieldnames(m.random));
n=m.runs;
pilot=struct('looks',[],'reason','fixed','metric',m.stopping.metric,'work',0);
if isRandom && strcmp(m.stopping.mode,'sequential')
    [n,pilot]=plan(m,x);
end
r=edl.evaluate(m,x,n,mod(m.seed+1,2^32),true);
w=r.intervals.(m.stopping.metric);
pilot.finalHalfWidth=(w(3)-w(2))/2;
pilot.precisionMet=pilot.finalHalfWidth<=m.precision;
pilot.degenerate=isRandom&&pilot.finalHalfWidth==0;
if pilot.degenerate,pilot.precisionMet=false;end
o.pilot=pilot; o.result=r;o.feasible=r.feasible;o.certified=false;
if strcmp(action,'optimize')
    o.feasible=r.feasible&&candidate.feasible;
    o.certified=o.feasible&&info.certified;
    o.status=info.status;
    if candidate.feasible && ~r.feasible
        o.status='Independent confirmation failed. Do not use this candidate.';
    elseif o.feasible && ~r.analytic
        o.status='Constraints met on both samples. Global optimality and future performance are not guaranteed.';
    end
else
    o.status='Fixed decision. No search performed.';
end
if strcmp(action,'optimize')&&isfield(m,'labStudy')
    spec=m.labStudy;
    shape=edl.cornerStudy(spec.names,spec.coef,spec.sense,reshape(spec.A,numel(spec.b),2),spec.ops,...
        spec.b,spec.lb,spec.ub,spec.plan,spec.altB);
    if shape.feasible&&shape.bounded&&abs(shape.bestScore-o.result.objective)<=1e-6*max(1,abs(shape.bestScore))
        o.corners=shape;
    end
end
o.seconds=toc(t);
end

function [n,p]=plan(m,x)
%% Predeclare the looks, split alpha, and avoid reusing pilot observations.
s=m.stopping; looks=unique([s.batch:s.batch:s.maxRuns s.maxRuns]);
level=1-(1-m.confidence)/numel(looks);
p=struct('looks',[],'reason','pilot cap','metric',s.metric,'work',0,'level',level,...
    'method','Bonferroni t (approximate)','seeds',[]);
v=zeros(s.maxRuns,1);prev=0;
for i=1:numel(looks)
    n=looks(i); seed=mod(m.seed+1000+i,2^32);
    a=edl.simulate(m,x,n-prev,seed,false);p.work=p.work+a.work;
    p.seeds(end+1)=seed;v(prev+1:n)=a.samples.(s.metric); prev=n;
    [~,sd,h]=edl.interval(v(1:n),level);
    if ~isempty(s.range)
        assert(all(v(1:n)>=s.range(1)&v(1:n)<=s.range(2)),'Pilot observations violate declared bounds.');
        p.method='Bonferroni Hoeffding';
        h=(s.range(2)-s.range(1))*sqrt(log(2/(1-level))/(2*n));
    end
    p.looks(end+1,:)=[n mean(v(1:n)) h];
    if h<=m.precision && (sd>0||~isempty(s.range))
        p.reason='pilot precision reached';break;
    end
end
end
