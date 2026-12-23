function o=noise(m,sizes,seeds,budgets)
%% Repeat the search and independent validation under a small factorial design.
m=edl.model(m);
if nargin<2,sizes=unique([max(30,floor(m.search.runs/4)) m.search.runs]);end
if nargin<3,seeds=mod(m.seed+[0 103 211],2^32);end
if nargin<4,budgets=m.search.budget;end
%% Validate the full design before running its first expensive search.
validateattributes(sizes,{'numeric'},{'nonempty','real','finite','integer','>=',30,'<=',1e6});
validateattributes(seeds,{'numeric'},{'nonempty','real','finite','integer','>=',0,'<',2^32});
validateattributes(budgets,{'numeric'},{'nonempty','real','finite','integer','>=',1,'<=',1e6});
sizes=double(sizes); seeds=double(seeds); budgets=double(budgets);
t=tic; rows=struct([]); i=0;
for b=budgets(:)'
    for n=sizes(:)'
        for seed=seeds(:)'
            q=m;q.seed=seed;q.search.runs=n;q.search.budget=b;q.stopping.mode='fixed';
            z=edl.solve(q); i=i+1;
            rows(i).seed=seed;rows(i).runs=n;rows(i).budget=b;rows(i).x=z.result.x;
            rows(i).search=z.candidate.objective;rows(i).confirmation=z.result.objective;
            rows(i).feasible=z.feasible;rows(i).evaluations=z.search.evaluated;
            rows(i).seconds=z.seconds;rows(i).analytic=z.result.analytic;
            rows(i).method=z.search.method;rows(i).checkSeed=z.result.run.seed;
        end
    end
end
o=struct('model',m,'action','noise','rows',rows,'seconds',toc(t),'version',version);
end
