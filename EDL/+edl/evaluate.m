function r=evaluate(m,x,n,seed,detail)
%% Expected rewards for scoring. Replication uncertainty is always kept separate.
if nargin<3,n=m.runs;end
if nargin<4,seed=m.seed;end
if nargin<5,detail=true;end
x=edl.checkX(m,x);
random=~isempty(m.matrix)||~isempty(m.events)||~isempty(fieldnames(m.random));
if ~random,n=1;end
chance=~isempty(m.chance.metric);
simulated=detail||chance;
if ~simulated
    [w,s]=edl.exact(m,x);simulated=isempty(fieldnames(w));
end
if simulated
    z=edl.simulate(m,x,n,seed,detail); w=z.exact;s=z.steady;
end
analytic=~isempty(fieldnames(w));
if strcmp(m.horizon,'steady')
    assert(~isempty(fieldnames(s)),'A unique CTMC steady state is required for steady optimization.');
    y=s;
elseif analytic
    y=w;
else
    y=struct(); keys=fieldnames(z.samples);
    for i=1:numel(keys)
        k=keys{i};v=z.samples.(k);
        if all(v==v(1)),y.(k)=v(1);else,y.(k)=mean(v);end
    end
end
env=m.constants; v=fieldnames(x);
for i=1:numel(v),env.(v{i})=x.(v{i});end
keys=fieldnames(y);
for i=1:numel(keys), env.(keys{i})=y.(keys{i});end
obj=edl.expr(m.objective,env);
g=edl.residuals(m); margin=zeros(1,numel(g));
for i=1:numel(g),margin(i)=edl.expr(g{i},env);end
ok=margin>=-m.search.tolerance;
secondary=[];
if ~isempty(m.objective2)
    secondary=edl.expr(m.objective2,env);
    ok(end)=margin(end)>=-32*eps(max([1 abs(secondary) abs(m.threshold)]));
end
prob=struct();
if chance
    hits=z.samples.(m.chance.metric)>=m.chance.cutoff;
    if strcmp(m.chance.sense,'min'),hits=z.samples.(m.chance.metric)<=m.chance.cutoff;end
    h=sum(hits);lb=0;
    if ~random,lb=h/n;
    elseif h>0,lb=betaincinv(1-m.confidence,h,n-h+1);end
    prob=struct('hits',h,'n',n,'estimate',h/n,'lower',lb,'required',m.chance.required);
    margin(end+1)=lb-m.chance.required;ok(end+1)=margin(end)>=0;
end
r=struct('x',x,'objective',obj,'residuals',margin,'feasible',all(ok),'metrics',y,...
    'steady',s,'analytic',analytic&&(~chance||~random),'secondary',secondary,'probability',prob);
if ~detail,return;end
r.run=z;r.intervals=struct();r.convergence=struct();r.suggested=struct();r.errors=struct();
r.supported=[];r.attainment=[];
points=unique(min(n,round(logspace(log10(min(n,30)),log10(n),11))));
for i=1:numel(keys)
    k=keys{i}; a=z.samples.(k);
    [ci,~,half]=edl.interval(a,m.confidence);r.intervals.(k)=ci;
    if random,r.suggested.(k)=max(30,ceil(n*(half/m.precision)^2));else,r.suggested.(k)=1;end
    history=zeros(numel(points),4);
    for j=1:numel(points)
        count=points(j);history(j,:)=[count,edl.interval(a(1:count),m.confidence)];
    end
    r.convergence.(k)=history;
    if isfield(w,k)
        r.errors.(k)=abs(ci(1)-w.(k));
    elseif isfield(m.references,k)
        r.errors.(k)=abs(ci(1)-m.references.(k));
    end
end
if strcmp(m.horizon,'window') && ~isempty(m.objective2) && isfield(r.intervals,m.objective2)
    ci=r.intervals.(m.objective2);v=z.samples.(m.objective2);
    if strcmp(m.sense2,'max')
        r.supported=ci(2)>=m.threshold;r.attainment=mean(v>=m.threshold);
    else
        r.supported=ci(3)<=m.threshold;r.attainment=mean(v<=m.threshold);
    end
    if random && all(v==v(1)),r.supported=[];end
end
end
