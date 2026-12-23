function o=sweep(src,key,grid)
%% Reoptimize after changing a constant or the secondary target, one at a time.
m=edl.model(src); t=tic; rows=struct([]);
assert(isnumeric(grid)&&isreal(grid)&&isvector(grid)&&~isempty(grid)&&all(isfinite(grid)),...
    'Enter a finite real numeric grid.');
if isstring(key)&&isscalar(key)&&~ismissing(key),key=char(key);end
assert(ischar(key)&&isrow(key)&&~isempty(key),'Enter one parameter name.');
grid=double(grid);
target=strcmp(key,'threshold')&&~isempty(m.objective2);
if target&&isfield(m.constants,key)
    error('EDL:Sweep','Ambiguous sweep. Rename the constant named threshold.');
elseif ~target&&~isfield(m.constants,key)
    error('EDL:Sweep','Choose a declared constant or an active threshold.');
end
for j=1:numel(grid)
    q=m;
    if target,q.threshold=grid(j);else,q.constants.(key)=grid(j);end
    z=edl.solve(q);
    rows(j).input=grid(j);rows(j).x=z.result.x;rows(j).feasible=z.feasible;
    rows(j).objective=z.result.objective;rows(j).metrics=z.result.metrics;
    rows(j).steady=z.result.steady;rows(j).certified=z.certified;rows(j).status=z.status;
    rows(j).seed=z.result.run.seed;rows(j).runs=z.result.run.n;
    rows(j).intervals=z.result.intervals;rows(j).probability=z.result.probability;
end
o=struct('model',m,'action','sweep','key',key,'rows',rows,'seconds',toc(t),'version',version);
end
