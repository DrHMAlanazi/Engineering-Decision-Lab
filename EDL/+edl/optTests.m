function optTests()
%% Closed-form benchmarks and safeguards for the optimization module.
m=edl.model(5);
before=rng;
[b,info]=edl.optimize(m);
assert(isequal(before,rng),'Search changed the caller RNG.');
assert(b.feasible && ~info.certified && info.evaluated<=m.search.budget);
assert(abs(b.x.x-200/3)<1e-4 && abs(b.objective-20000/3)<1e-4);
assert(isequal(info.theory.hessian,diag([2,4])) && info.theory.convexProblem);
assert(info.theory.stationarity<1e-5 && info.theory.complementarity<1e-5);
assert(~isempty(info.theory.gapBound) && info.theory.gapBound<1e-4);
assert(numel(info.comparison)==2 && numel(info.history)==info.evaluated);
m.search.method='de';
m.search.budget=17;
[b1,p1]=edl.optimize(m);
[b2,p2]=edl.optimize(m);
assert(isequal(b1.x,b2.x) && isequal(p1.history,p2.history));
assert(p1.evaluated<=17 && ~p1.certified && strcmp(p2.method,'de'));
m.search.method='linear';
rejected=false;
try
    edl.optimize(m);
catch err
    rejected=strcmp(err.identifier,'edl:linear');
end
assert(rejected && isequal(before,rng),'Incorrect LP classification or RNG restoration.');

%% Verify bounded LP, equality, maximization, integer slices and strict thresholds.
m=edl.model(10);
[b,p]=edl.optimize(m);
assert(p.certified && p.affine && abs(b.objective-38)<1e-6);
m.constraints={'x+y==10','x<=6'};
m.objective='x-2*y+1';
m.sense='max';
[b,p]=edl.optimize(m);
assert(p.certified && abs(b.x.x-6)<1e-6 && abs(b.objective+1)<1e-6);
m=edl.model(11);
[b,p]=edl.optimize(m);
assert(p.certified && b.x.modules==3 && abs(b.x.rental-4)<1e-6);
m=edl.model(14);
m.objective='x'; m.objective2='x'; m.sense2='max'; m.threshold=5+1e-8;
[b,p]=edl.optimize(m);
assert(p.certified && b.x.x==6);
m.threshold=11;
[b,p]=edl.optimize(m);
assert(~b.feasible && p.exhaustive && ~p.certified);
m.objective2='';
m.chance.metric='loss'; m.chance.sense='min'; m.chance.cutoff=1;
[b,p]=edl.optimize(m);
assert(~p.affine && ~p.certified && b.x.x==4);

%% Internal comparisons are part of the expression, not extra constraints.
m=edl.model(14);
m.constraints={'((where(x>=6,x,0)==7))','where(x!=0,1,-1)'};
[b,p]=edl.optimize(m);
assert(b.feasible && b.x.x==7 && p.certified && ~p.affine);
assert(isequal(b.residuals,[0 0 1]));
for bad={'x>3','x~=2','x>=1<=2','x>=1) + (x<=2'}
    m.constraints=bad;
    rejected=false;
    try
        edl.residuals(m);
    catch
        rejected=true;
    end
    assert(rejected,'Invalid outer comparison or unmatched parentheses accepted.');
end
%% Never reinterpret invalid numeric inputs as character codes or names.
for bad={NaN,Inf,1+2i,[52 50]}
    rejected=false;
    try
        edl.expr(bad{1});
    catch err
        rejected=strcmp(err.identifier,'EDL:Expression');
    end
    assert(rejected,'Invalid numeric literal accepted.');
end

%% Full enumeration of sample estimates does not certify the population optimum.
m=edl.model(2);
[b,p]=edl.optimize(m);
assert(b.feasible && p.exhaustive && ~p.certified);
fprintf('PASS: optimization methods, expressions, margins, RNG restoration, strict targets and KKT diagnostics.\n');
end
