function [best,info]=optimize(m)
%% Search under a fixed seed. The caller confirms the winner using new draws.
%% Search feasibility uses edl.evaluate, including the mandatory secondary limit.
prior=rng;
restore=onCleanup(@()rng(prior)); %#ok<NASGU>
rng(mod(double(m.seed)+104729,2^32),'twister');
[best,info]=runSearch(m);
end

function [best,info]=runSearch(m)
startTime=tic;
names=fieldnames(m.variables);
d=numel(names);
lo=zeros(1,d); hi=lo; integers=false(1,d);
for j=1:d
    v=m.variables.(names{j});
    lo(j)=v{1}; hi(j)=v{2}; integers(j)=strcmp(v{3},'int');
end
requested=lower(m.search.method);
budget=m.search.budget;
tolerance=m.search.tolerance;
if ~any(strcmp(requested,{'auto','enumerate','de','hybrid','linear'}))
    error('edl:method','Unknown search method.');
end
if ~isscalar(budget) || ~isfinite(budget) || budget<1 || budget~=floor(budget)
    error('edl:budget','The search budget must be a positive integer.');
end
if d==0
    domain='evaluation';
elseif all(integers)
    domain='integer';
elseif any(integers)
    domain='mixed';
else
    domain='continuous';
end
stochastic=~isempty(m.events) || ~isempty(m.matrix) || ~isempty(fieldnames(m.random));
[affine,rows,planes]=edl.optAffine(m,names);
if stochastic
    structure='stochastic';
elseif affine
    structure='affine';
else
    structure='general';
end
if all(integers | lo==hi)
    total=prod(hi-lo+1);
else
    total=Inf;
end
direction=1;
if strcmp(m.sense,'max'), direction=-1; end

history=struct('idx',{},'x',{},'objective',{},'feasible',{},'violation',{}, ...
    'incumbent',{},'method',{},'metrics',{},'steady',{});
comparison=struct('method',{},'objective',{},'feasible',{},'evaluations',{},'seconds',{});
cache=containers.Map('KeyType','char','ValueType','double');
best=[]; bestKey=[Inf Inf Inf]; bestPoint=[];
count=0; analytic=true; proven=false;
phase=''; phaseStart=[]; phaseCount=0; phaseKey=[]; phaseObjective=[];
reason=''; method=''; exhaustive=false;

if total==1
    method='single';
    reason='All decision values fixed.';
    beginPhase(method); score(lo); endPhase();
    exhaustive=true;
elseif strcmp(requested,'enumerate') || ...
        (total<=budget && (strcmp(requested,'auto') || (strcmp(requested,'linear') && affine)))
    if total>budget
        error('edl:enumeration','Enumeration requires finite discrete choices within the evaluation budget.');
    end
    method='enumerate';
    reason='The finite decision domain fits the evaluation budget.';
    beginPhase(method);
    for index=0:total-1
        trial=lo;
        remIndex=index;
        for j=d:-1:1
            sizeJ=hi(j)-lo(j)+1;
            trial(j)=lo(j)+mod(remIndex,sizeJ);
            remIndex=floor(remIndex/sizeJ);
        end
        score(trial);
    end
    endPhase();
    exhaustive=true;
else
    if strcmp(requested,'linear') && ~affine
        error('edl:linear','Linear search requires verified affine deterministic expressions.');
    end
    useLP=affine && any(strcmp(requested,{'auto','linear'}));
    if useLP
        [plans,note]=edl.optLinear(rows,lo,hi,integers,tolerance,budget);
        for h=1:numel(plans)
            if count>=budget, break; end
            lp=plans(h);
            beginPhase(lp.method);
            [keyLP,pointLP]=score(lp.point);
            endPhase();
            if keyLP(1)==0
                val=keyLP(3)-rows(1,end);
                gapTol=max(tolerance,128*eps(max(1,abs(val))));
                valid=~isempty(lp.bound) && abs(val-lp.bound)<=gapTol;
                proven=proven || (abs(val-rows(1,1:d)*pointLP.')<=gapTol && (valid || lp.proven));
            end
        end
        method='linear';
        reason=strtrim(['Verified affine rows with finite bounds. ' note]);
    end
    if ~proven && count<budget
        if useLP
            reason=[reason ' No LP certificate. Continuing with a bounded search.'];
        else
            reason='Bounded population search with feasible candidates ranked first.';
        end
        limit=budget;
        if strcmp(requested,'de')
            method='de';
        else
            method='hybrid';
            limit=count+ceil(0.55*(budget-count));
        end
        beginPhase('DE');
        explore(lo,hi,integers,limit-count,@score,@spent,limit);
        endPhase();
        if strcmp(method,'hybrid') && count<budget
            beginPhase('local poll');
            refine(lo,hi,integers,planes,bestPoint,@score,@spent,budget);
            endPhase();
        end
    end
    exhaustive=isfinite(total) && count==total;
end
certified=isempty(m.chance.metric) && best.feasible && analytic && (exhaustive || proven);
if ~best.feasible
    if exhaustive && analytic
        status='No feasible point on the fully evaluated domain';
    else
        status='No feasible candidate found; infeasibility unproven';
    end
elseif certified
    status='Optimal within the model and numerical tolerances';
elseif ~analytic
    status='Candidate under the search sample; independent confirmation required';
else
    status='Feasible candidate; global optimum unproven';
end
info=struct('method',method,'domain',domain,'structure',structure,'affine',affine, ...
    'affineRows',rows,'evaluated',count,'exhaustive',exhaustive,'certified',certified, ...
    'seconds',toc(startTime),'reason',reason,'status',status,'comparison',comparison, ...
    'history',history);
info.names=names;
info.theory=edl.optTheory(m,names,lo,hi,integers,planes,bestPoint,best.feasible);

    function beginPhase(label)
        phase=label;
        phaseCount=count;
        phaseStart=tic;
        phaseKey=[Inf Inf Inf];
        phaseObjective=[];
    end

    function endPhase()
        if isempty(phaseObjective), return; end
        comparison(end+1)=struct('method',phase,'objective',phaseObjective, ...
            'feasible',phaseKey(1)==0,'evaluations',count-phaseCount,'seconds',toc(phaseStart));
    end

    function n=spent()
        n=count;
    end

    function [key,z]=score(z)
        z=max(lo,min(hi,z));
        z(integers)=round(z(integers));
        z(z==0)=0;
        id=['v' sprintf('%.17g,',z)];
        if isKey(cache,id)
            previous=history(cache(id));
            key=[~previous.feasible previous.violation direction*previous.objective];
            obj=previous.objective;
        else
            if count>=budget, key=[Inf Inf Inf]; return; end
            decision=struct();
            for col=1:d, decision.(names{col})=z(col); end
            candidate=edl.evaluate(m,decision,m.search.runs,m.seed,false);
            obj=candidate.objective;
            analytic=analytic && candidate.analytic;
            violation=0;
            if ~candidate.feasible
                violation=sum(max(0,-candidate.residuals(:)));
            end
            key=[~candidate.feasible violation direction*obj];
            if better(key,bestKey)
                best=candidate;
                bestKey=key;
                bestPoint=z;
            end
            count=count+1;
            cache(id)=count;
            incumbent=[];
            if best.feasible, incumbent=best.objective; end
            history(count)=struct('idx',count,'x',decision,'objective',obj, ...
                'feasible',logical(candidate.feasible),'violation',violation, ...
                'incumbent',incumbent,'method',phase,'metrics',candidate.metrics, ...
                'steady',candidate.steady);
        end
        if better(key,phaseKey)
            phaseKey=key;
            phaseObjective=obj;
        end
    end
end

function yes=better(a,b)
%% Feasible first, then least aggregate violation, then signed objective.
i=find(a~=b,1);
yes=~isempty(i) && a(i)<b(i);
end

function explore(lo,hi,ints,quota,score,spent,limit)
%% DE/rand/1/bin. Same seed across candidates supplies common random numbers.
d=numel(lo);
sizePop=min(quota,max(8,6*d));
pop=zeros(sizePop,d); keys=zeros(sizePop,3);
for j=1:sizePop
    z=lo+rand(1,d).*(hi-lo);
    if j==1, z=lo+0.5*(hi-lo); end
    if j==2, z=lo; end
    if j==3, z=hi; end
    [keys(j,:),pop(j,:)]=score(z);
end
if sizePop<4, return; end
stale=0;
while spent()<limit && stale<6
    before=spent();
    for j=1:sizePop
        if spent()>=limit, break; end
        ids=randperm(sizePop,4);
        ids(ids==j)=[];
        u=pop(ids(1),:)+(0.5+0.45*rand)*(pop(ids(2),:)-pop(ids(3),:));
        fromMutant=rand(1,d)<0.85;
        fromMutant(randi(d))=true;
        z=pop(j,:);
        z(fromMutant)=u(fromMutant);
        if any(ints) && rand<0.18
            k=randi(d);
            z(k)=lo(k)+rand*(hi(k)-lo(k));
        end
        if stale>1, z=lo+rand(1,d).*(hi-lo); end
        [key,z]=score(z);
        if better(key,keys(j,:))
            keys(j,:)=key; pop(j,:)=z;
        end
    end
    if spent()==before, stale=stale+1; else, stale=0; end
end
end

function refine(lo,hi,ints,planes,point,score,spent,budget)
%% Use directions tangent to affine constraints, then coordinate polls.
%% A parabolic trial is considered only for equally spaced continuous probes.
span=hi-lo;
d=numel(lo);
directions=[];
midpoint=lo+0.5*span;
if ~isempty(planes)
    for i=1:size(planes,1)
        a=planes(i,1:d).*span;
        [mag,pivot]=max(abs(a));
        if mag==0, continue; end
        for j=find(a~=0)
            if j==pivot, continue; end
            v=zeros(1,d);
            v(j)=1;
            v(pivot)=-a(j)/a(pivot);
            directions=[directions;v/max(abs(v))]; %#ok<AGROW>
        end
    end
end
directions=[directions;eye(d)];
[base,point]=score(point);
[anchor,midpoint]=score(midpoint);
if better(anchor,base), base=anchor; point=midpoint; end
%% Include feasible projections of the initial point near linear boundaries.
for i=1:size(planes,1)
    if spent()>=budget, return; end
    a=planes(i,1:d);
    u=(span.^2).*a;
    if a*u.'==0, continue; end
    trial=point-(point*a.'+planes(i,end))*u/(a*u.');
    [key,x]=score(trial);
    if better(key,base), point=x; base=key; end
end
step=0.25;
for sweep=1:80
    starting=base;
    for k=1:size(directions,1)
        if spent()>=budget, return; end
        dv=step*directions(k,:).*span;
        dv(ints)=sign(dv(ints)).*max(1,round(abs(dv(ints))));
        if ~any(dv), continue; end
        original=point;
        old=base;
        if sweep==1 && k==1 && size(directions,1)>d && anchor(1)==0
            original=midpoint;
            old=anchor;
        end
        [plus,a]=score(original+dv);
        [minus,b]=score(original-dv);
        if better(plus,base), base=plus; point=a; end
        if better(minus,base), base=minus; point=b; end
        if ~any(dv(ints)) && plus(1)==0 && minus(1)==0 && old(1)==0 && ...
                all(original+dv<=hi) && all(original+dv>=lo) && ...
                all(original-dv<=hi) && all(original-dv>=lo)
            bend=plus(3)+minus(3)-2*old(3);
            if bend>0
                fraction=0.5*(minus(3)-plus(3))/bend;
                if abs(fraction)<2 && abs(fraction)>1e-10
                    [key,x]=score(original+fraction*dv);
                    if better(key,base), base=key; point=x; end
                end
            end
        end
    end
    if ~better(base,starting)
        step=step/2;
        if step<1e-8 || (all(ints) && all(step*span<1)), break; end
    end
end
end
