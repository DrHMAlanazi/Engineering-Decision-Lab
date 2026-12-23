function out=simulate(m,x,n,seed,detail)
%% Simulate independent replications of a normalized model and a fixed decision.
%% All state indices in user expressions and traces are zero based.
%% For reproducibility, the incoming global RNG state is restored even on error.
if nargin<5, detail=true; end
validateattributes(n,{'numeric'},{'scalar','real','finite','integer','>=',1,'<=',1e6});
validateattributes(seed,{'numeric'},{'scalar','real','finite','integer','>=',0,'<',2^32});
n=double(n); seed=double(seed); x=edl.checkX(m,x);
prev=rng; restore=onCleanup(@() rng(prev)); %#ok<NASGU>
rng(seed,'twister');
keys=fieldnames(m.metrics); vars=fieldnames(m.random);
events=~isempty(m.events); markov=~isempty(m.matrix);
if isempty(keys), error('EDL:Metric','Define at least one metric.'); end
if markov && (events || ~isempty(vars))
    error('EDL:Mixed','DTMC transitions use fixed parameters or decision values only.');
end
if ~events && ~isempty(fieldnames(m.states))
    error('EDL:Mixed','State variables require event definitions.');
end
if n*(numel(keys)+numel(vars)+numel(m.events)+numel(fieldnames(m.states)))>1.5e7
    error('EDL:Size','Reduce replications or dimension for this model.');
end
env=m.constants; names=fieldnames(x);
for j=1:numel(names), env.(names{j})=x.(names{j}); end
diagData=struct(); initialInputs=struct();
for j=1:numel(vars)
    k=vars{j};
    if detail
        [v,info]=edl.sample(m.random.(k),n); diagData.(k)=info;
    else
        v=edl.sample(m.random.(k),n);
    end
    env.(k)=v; initialInputs.(k)=v(1);
end
if detail && isempty(vars) && (markov || (events && any(~strcmp({m.events.clock},'fixed'))))
    %% Diagnose the first source uniforms without consuming extra random draws.
    saved=rng;
    [~,info]=edl.sample({'uniform',0,1},n); diagData.uniform=info;
    rng(saved);
end
r=[];
if events, r=edl.simRules(m); end
[ref,steady,math]=edl.exact(m,x,r);
trace=struct([]); work=n;
if isfield(m,'callback')
    u=struct();
    for j=1:numel(vars),u.(vars{j})=env.(vars{j});end
    raw=m.callback(x,m.constants,u);
    assert(isstruct(raw)&&isscalar(raw),'Custom callback must return a scalar structure.');
    y=struct();
    for j=1:numel(keys),k=keys{j};y.(k)=column(raw.(k),n);end
elseif events
    [y,trace,work]=paths(m,r,env,n,detail,keys);
elseif markov
    [y,trace,work]=chain(m,math,n,detail,keys);
else
    y=struct();
    for j=1:numel(keys)
        key=keys{j};
        if isempty(vars), v=ref.(key); else, v=edl.expr(m.metrics.(key),env); end
        y.(key)=column(v,n);
    end
end
out=struct('samples',y,'exact',ref,'steady',steady,'math',math,...
    'trace',trace,'diagnostics',diagData,'work',work,'seed',seed,'n',n,...
    'firstInputs',initialInputs);
end

function [y,trace,work]=chain(m,math,n,detail,keys)
%% Propagate the state by conditional inverse CDF, without a toolbox.
P=math.P; ns=size(P,1); cdf=cumsum(P,2);
work=m.steps*n;
if work*ns>3e8
    error('EDL:Size','Reduce replications, chain length or number of states.');
end
idx=repmat(m.initial+1,n,1);
trace=struct([]); p=math.pi0;
for j=1:m.steps
    old=idx(1)-1;
    u=rand(n,1); next=ones(n,1);
    for k=1:ns-1
        next=next+double(u>=cdf(idx,k));
    end
    idx=next;
    if detail && (j<=499 || j==m.steps)
        if j==m.steps, p=math.piEnd; else, p=p*P; p=p/sum(p); end
        empirical=accumarray(idx,1,[ns 1])'/n;
        item=struct('time',j,'step',j,'event','transition','before',struct('state',old),...
            'after',struct('state',idx(1)-1),'exact',p,'simulation',empirical);
        if isempty(trace), trace=item; else, trace(end+1)=item; end %#ok<AGROW>
    end
end
y=struct();
for j=1:numel(keys), y.(keys{j})=math.R(idx,j); end
end

function [y,trace,work]=paths(m,r,env,n,detail,keys)
%% GSMP. Fixed and Weibull clocks retain their absolute deadlines
%% while enabled, reset after firing, and are discarded on disablement.
%% Exponential clocks redraw at each transition by memorylessness.
%% Ties follow declaration order with re-evaluation before another firing.
%% The interval is half-open: a clock at the horizon does not update the state.
s=fieldnames(m.states);
for i=1:numel(s)
    b=m.states.(s{i});
    env.(s{i})=repmat(double(b(1)),n,1);
end
f=cell(size(keys)); y=struct();
for i=1:numel(keys)
    f{i}=edl.expr(m.metrics.(keys{i}));
    y.(keys{i})=zeros(n,1);
end
nr=numel(r); w=m.warmup; T=m.duration; horizon=w+T;
deadlines=inf(n,nr); t=zeros(n,1); work=0; trace=struct([]);
fixed=strcmp({r.clock},'fixed'); fixedIds=find(fixed);
if ~isempty(fixedIds)
    %% Carry the rounding error of each fixed schedule across repeated firings.
    drift=zeros(n,nr); carry=zeros(n,1);
end
for iteration=1:50000
    if iteration*n*nr>2e8
        error('EDL:Work','Clock work budget exceeded. Reduce the horizon, event count or replications.');
    end
    active=t<horizon;
    for j=1:nr
        e=r(j);
        on=active & (column(edl.expr(e.enabled,env),n)>0);
        if strcmp(e.clock,'rate')
            rates=zeros(n,1);
            if any(on)
                rates(on)=edl.expr(e.value,subset(env,on));
                if any(rates<0) || any(~isfinite(rates))
                    error('EDL:Rate','Invalid rate for event %s.',e.name);
                end
            end
            %% One innovation per path, including disabled paths, aligns random
            %% numbers across alternative decisions with unchanged event order.
            innovation=-log(max(realmin,rand(n,1)));
            deadlines(:,j)=inf;
            on=rates>0;
            deadlines(on,j)=t(on)+innovation(on)./rates(on);
            if any(deadlines(on,j)<=t(on))
                error('EDL:Clock','Waiting time below clock resolution. Rescale event %s.',e.name);
            end
        else
            deadlines(~on,j)=inf;
            reset=on & isinf(deadlines(:,j));
            if strcmp(e.clock,'weibull')
                factor=(-log(max(realmin,rand(n,1)))).^(1/e.shape);
            else
                factor=ones(n,1);
            end
            if any(reset)
                delay=factor(reset).*edl.expr(e.value,subset(env,reset));
                if any(delay<=0) || any(~isfinite(delay))
                    error('EDL:Delay','Event %s requires a finite positive delay.',e.name);
                end
                if fixed(j)
                    delay=delay-carry(reset);
                end
                deadlines(reset,j)=t(reset)+delay;
                if any(deadlines(reset,j)<=t(reset))
                    error('EDL:Clock','Delay below clock resolution. Rescale event %s.',e.name);
                end
                if fixed(j)
                    drift(reset,j)=(deadlines(reset,j)-t(reset))-delay;
                end
            end
        end
    end
    [h,win]=min(deadlines,[],2);
    h=min(h,horizon);
    if ~isempty(fixedIds)
        %% Decimal schedules can agree mathematically yet differ by one ULP.
        %% Snap only fixed timers and keep declaration order for simultaneous events.
        timed=reshape(fixed(win),n,1) & active;
        h(timed & horizon-h<=eps(horizon))=horizon;
        if numel(fixedIds)>1
            gap=eps(h);
            for j=fixedIds
                tied=timed & h<horizon & deadlines(:,j)-h<=gap;
                win(tied)=min(win(tied),j);
                deadlines(tied,j)=h(tied);
            end
        end
        carry=drift((1:n)'+(win-1)*n);
    end
    %% Use the specified duration at the final endpoint even when w+T rounds.
    elapsed=max(0,h-w); elapsed(h==horizon)=T;
    weight=max(0,elapsed-max(0,t-w))/T;
    weight(~active)=0;
    for i=1:numel(keys)
        k=keys{i};
        y.(k)=y.(k)+weight.*column(edl.expr(f{i},env),n);
    end
    fire=h<horizon;
    record=detail && active(1) && numel(trace)<200;
    if record
        name='end';
        if fire(1), name=r(win(1)).name; end
        item=struct('time',h(1),'start',t(1),'event',name,...
            'before',firstState(env,s),'after',struct(),'clocks',max(0,deadlines(1,:)-t(1)),...
            'weight',weight(1));
    end
    t=h; work=work+sum(fire);
    for j=1:nr
        hit=fire & (win==j);
        if ~any(hit), continue; end
        deadlines(hit,j)=inf;
        %% Event masks are disjoint. Preserve all original values for assignments.
        old=subset(env,hit);
        for i=1:numel(r(j).targets)
            k=r(j).targets{i};
            value=edl.expr(r(j).set.(k),old);
            b=m.states.(k);
            if any(~isfinite(value)) || any(value<0) || any(value>b(2))
                error('EDL:State','Event %s leaves state %s outside its bounds.',r(j).name,k);
            end
            updated=env.(k); updated(hit)=value; env.(k)=updated;
        end
    end
    if record
        item.after=firstState(env,s);
        if isempty(trace), trace=item; else, trace(end+1)=item; end %#ok<AGROW>
    end
    if ~any(fire)
        for i=1:numel(keys)
            if any(~isfinite(y.(keys{i})))
                error('EDL:Metric','Time average overflow. Rescale metric %s.',keys{i});
            end
        end
        return
    end
end
error('EDL:Work','Event iteration budget exceeded. Check event rates, delays and horizon.');
end

function d=subset(env,mask)
if all(mask), d=env; return; end
d=env; names=fieldnames(env);
for j=1:numel(names)
    k=names{j}; z=env.(k);
    if ~isscalar(z), d.(k)=z(mask); end
end
end

function d=firstState(env,s)
d=struct();
for k=1:numel(s)
    value=env.(s{k}); d.(s{k})=value(1);
end
end

function v=column(v,n)
if ~(isnumeric(v)||islogical(v)) || ~isreal(v) || any(~isfinite(v(:)))
    error('EDL:Value','Require finite real-valued expressions.');
end
if isscalar(v)
    v=repmat(double(v),n,1);
elseif isvector(v) && numel(v)==n
    v=double(v(:));
else
    error('EDL:Size','Expected one value per replication.');
end
end
