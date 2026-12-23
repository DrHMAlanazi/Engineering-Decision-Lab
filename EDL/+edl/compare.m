function o=compare(m)
%% Paired or independent replications and intervals relative to the first scenario.
t=tic; m=edl.model(m); sc=m.scenarios;
assert((iscell(sc)||isstruct(sc))&&isvector(sc)&&~isempty(sc)&&numel(sc)<=100,...
    'Provide 1 to 100 scenarios, first one is the baseline.');
rows=struct([]); keys=fieldnames(m.metrics);
for j=1:numel(sc)
    if iscell(sc),p=sc{j};else,p=sc(j);end
    assert(isstruct(p)&&isscalar(p)&&isfield(p,'name')&&isfield(p,'values')&&isstruct(p.values)&&isscalar(p.values),...
        'Use a name and one values object for each scenario.');
    if isstring(p.name)&&isscalar(p.name)&&~ismissing(p.name),p.name=char(p.name);end
    assert(ischar(p.name)&&isrow(p.name)&&~isempty(strtrim(p.name)),'Specify one non-empty scenario name.');
    assert(all(ismember(fieldnames(p),{'name','values','duration','warmup','steps'})),'Unknown scenario field.');
    q=m; x=q.baseline; f=fieldnames(p.values);
    for i=1:numel(f)
        k=f{i};
        if isfield(x,k),x.(k)=p.values.(k);
        elseif isfield(q.constants,k),q.constants.(k)=p.values.(k);
        else,error('EDL:Scenario','Undefined input %s',k);end
    end
    for f={'duration','warmup','steps'}
        k=f{1};if isfield(p,k),q.(k)=p.(k);end
    end
    q.baseline=x; q=edl.model(q); x=q.baseline;
    stream=j;if m.paired,stream=1;end
    a=edl.simulate(q,x,q.runs,mod(q.seed+2*stream-1,2^32),true);
    rows(j).name=p.name; rows(j).x=x;rows(j).seed=a.seed; rows(j).duration=q.duration;
    rows(j).constants=q.constants;
    rows(j).warmup=q.warmup;rows(j).steps=q.steps;rows(j).exact=a.exact;rows(j).steady=a.steady;
    for i=1:numel(keys)
        k=keys{i};v=a.samples.(k);[z,sd]=edl.interval(v,q.confidence);
        rows(j).intervals.(k)=z;
        if j==1
            if m.paired,ref.(k)=v;else,ref.(k)=[z(1) sd numel(v)];end
            d=[0 0 0];ad=d;
        elseif m.paired
            d=edl.interval(v-ref.(k),q.confidence);
            ad=edl.interval(v-ref.(k),1-(1-q.confidence)/(numel(sc)-1));
        else
            stats=[z(1) sd numel(v)];
            d=welch(stats,ref.(k),1-q.confidence);
            ad=welch(stats,ref.(k),(1-q.confidence)/(numel(sc)-1));
        end
        rows(j).difference.(k)=d;rows(j).adjusted.(k)=ad;
    end
end
o=struct('model',m,'action','compare','rows',rows,'seconds',toc(t),'version',version);
end
function ci=welch(x,y,alpha)
%% Scale the standard errors before computing the Welch degrees of freedom.
%% Squaring unscaled variances can overflow even for finite intervals.
nx=x(3); ny=y(3); a=x(2)/sqrt(nx); b=y(2)/sqrt(ny);
z=x(1)-y(1); se=hypot(a,b);
if se==0,h=0;
else
    nu=1/((a/se)^4/(nx-1)+(b/se)^4/(ny-1));
    u=betaincinv(alpha,nu/2,.5); h=se*sqrt(nu*(1-u)/u);
end
ci=[z z-h z+h];
assert(all(isfinite(ci)),'Nonfinite Welch interval. Rescale the scenario outcomes.');
end
