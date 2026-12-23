function [window,steady,math] = exact(m,x,rules)
%% Independent expectations for a deterministic formula, a DTMC or a CTMC.
%% For a DTMC the estimand is the terminal reward after m.steps transitions.
%% For a CTMC it is the time average over [warmup,warmup+duration).
%% No analytical claim is made for general clocks or random parameters.
window=struct(); steady=struct(); math=struct();
if isfield(m,'callback') || ~isempty(fieldnames(m.random)), return; end
if nargin<3, x=edl.checkX(m,x); end
env=m.constants; dec=fieldnames(x);
for j=1:numel(dec), env.(dec{j})=x.(dec{j}); end
names=fieldnames(m.metrics);
if ~isempty(m.matrix)
    if ~isempty(m.events), error('EDL:Mixed','Choose events or a transition matrix.'); end
    P=transition(m.matrix,env);
    n=size(P,1);
    validateattributes(m.initial,{'numeric'},{'scalar','integer','nonnegative','<',n});
    validateattributes(m.steps,{'numeric'},{'scalar','integer','>=',1,'<=',100000});
    init=zeros(1,n); init(m.initial+1)=1;
    env.state=(0:n-1)';
    R=rewards(m,env,n,names);
    pend=probabilities(init*(P^m.steps));
    window=asStruct(names,pend*R);
    %% A unique invariant vector need not be the limiting law of a periodic chain.
    stat=invariant(P-eye(n));
    math=struct('P',P,'R',R,'metricNames',{names},'states',env.state,...
        'stateNames',{{'state'}},'pi0',init,'piEnd',pend,'piSteady',stat,...
        'estimand','Terminal reward; invariant vector need not be a limit');
    return
end
if isempty(m.events)
    window=asStruct(names,rewards(m,env,1,names));
    return
end
if ~all(strcmp({m.events.clock},'rate')), return; end
if nargin<3, rules=edl.simRules(m); end
%% Enumerate only states reachable from the given start. Each enabled event
%% uses the same pre-transition values for all simultaneous assignments.
s=fieldnames(m.states);
b=zeros(numel(s),2);
for i=1:numel(s), b(i,:)=reshape(m.states.(s{i}),1,2); end
if any(b(:)~=fix(b(:))) || any(b(:)>flintmax), return; end
cap=128;
states=zeros(cap,numel(s)); states(1,:)=b(:,1)';
Q=zeros(cap); n=1; i=1;
while i<=n
    d=env;
    for k=1:numel(s), d.(s{k})=states(i,k); end
    for j=1:numel(rules)
        r=rules(j);
        if edl.expr(r.enabled,d)<=0, continue; end
        rate=edl.expr(r.value,d);
        if ~isfinite(rate) || rate<0
            error('EDL:Rate','Invalid rate in event %s.',r.name);
        end
        if rate==0, continue; end
        next=states(i,:);
        for a=1:numel(r.targets)
            key=r.targets{a};
            next(strcmp(s,key))=edl.expr(r.set.(key),d);
        end
        if any(~isfinite(next)) || any(next<0) || any(next>b(:,2)')
            error('EDL:State','Event %s leaves declared state bounds.',r.name);
        end
        if any(next~=fix(next)), return; end
        k=find(all(bsxfun(@eq,states(1:n,:),next),2),1);
        if isempty(k)
            if n>=cap, return; end
            n=n+1; states(n,:)=next; k=n;
        end
        if i~=k, Q(i,k)=Q(i,k)+rate; end
    end
    Q(i,i)=-sum(Q(i,:));
    i=i+1;
end
[states,order]=sortrows(states(1:n,:));
Q=Q(order,order);
init=double(order(:)'==1);
for k=1:numel(s), env.(s{k})=states(:,k); end
R=rewards(m,env,n,names);
w=m.warmup; T=m.duration;
%% The upper-right block integrates exp(Q*t) without inverting singular Q.
%% Time is normalized to [0,1]. An identity block yields occupation fractions.
if any(~isfinite(Q(:))) || ~isfinite(norm(Q,inf)*(T+w))
    error('EDL:Rate','Generator/time product overflows. Rescale the model.');
end
if w>0, start=probabilities(init*expm(Q*w)); else, start=init; end
F=expm([Q*T eye(n); zeros(n,2*n)]);
occ=probabilities(start*F(1:n,n+1:2*n));
pend=probabilities(start*F(1:n,1:n));
window=asStruct(names,occ*R);
stat=invariant(Q);
if ~isempty(stat), steady=asStruct(names,stat*R); end
math=struct('Q',Q,'R',R,'metricNames',{names},'stateNames',{s},...
    'states',states,'pi0',init,'piEnd',pend,'piWindow',occ,...
    'piSteady',stat,'estimand','Mean reward over the measurement window');
end

function p=probabilities(p)
%% Reject unstable matrix calculations before removing small roundoff drift.
%% Over long horizons, a drift in total mass can change a threshold decision.
if any(~isfinite(p)) || abs(sum(p)-1)>1e-7 || min(p)<-1e-9
    error('EDL:Condition','Unstable state probabilities. Rescale or shorten the model.');
end
p=max(0,p); p=p/sum(p);
end

function R=rewards(m,env,n,names)
R=zeros(n,numel(names));
for j=1:numel(names)
    v=edl.expr(m.metrics.(names{j}),env);
    if ~isreal(v) || any(~isfinite(v(:))) || ~(isscalar(v)||numel(v)==n)
        error('EDL:Metric','Invalid reward %s.',names{j});
    end
    R(:,j)=v(:);
end
end

function y=asStruct(names,v)
if ~isreal(v) || any(~isfinite(v)), error('EDL:Metric','Invalid analytical mean.'); end
y=struct();
for j=1:numel(names), y.(names{j})=v(j); end
end

function p=invariant(Q)
%% Avoid claiming a unique stationary solution when the equations are singular.
n=size(Q,1); p=[];
if n==1, p=1; return; end
scale=norm(Q,inf); if scale==0, return; end
B=Q'/scale; B(n,:)=1;
if rcond(B)<=1e-13, return; end
v=(B\[zeros(n-1,1);1])';
if all(isfinite(v)) && min(v)>=-1e-10 && norm(v*Q/scale,inf)<1e-9
    v=max(0,v); p=v/sum(v);
end
end

function P=transition(M,env)
if iscell(M)
    if isvector(M) && all(cellfun(@(v) iscell(v) || (isnumeric(v) && ~isscalar(v)), M))
        rows=cell(numel(M),1);
        for j=1:numel(M)
            row=M{j};
            if isnumeric(row), row=num2cell(row); end
            rows{j}=reshape(row,1,[]);
        end
        M=vertcat(rows{:});
    end
    P=zeros(size(M));
    for j=1:numel(M)
        entry=M{j};
        if ~(ischar(entry) || (isstring(entry) && isscalar(entry)) || ...
                (isnumeric(entry) && isreal(entry) && isscalar(entry)))
            error('EDL:Matrix','Use one number or expression per transition probability.');
        end
        P(j)=edl.expr(entry,env);
    end
else
    P=M;
end
if ~isnumeric(P) || ~isreal(P) || ~ismatrix(P) || size(P,1)~=size(P,2) || ...
        size(P,1)>256 || any(~isfinite(P(:))) || any(P(:)<0) || any(abs(sum(P,2)-1)>1e-10)
    error('EDL:Matrix','Use a square transition matrix with 1 to 256 nonnegative rows summing to 1.');
end
P=double(P);
P=bsxfun(@rdivide,P,sum(P,2));
end
