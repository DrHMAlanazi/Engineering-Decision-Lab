function RunTests(withUI)
%% RunTests() verifies the numerical core. RunTests(true) additionally requires MATLAB graphics.
if nargin<1,withUI=false;end
if withUI&&exist('OCTAVE_VERSION','builtin')
    error('EDL:NativeUI','RunTests(true) requires MATLAB graphics. RunTests(false) runs the numerical checks.');
end
t=tic;
saved=rng;
assert(edl.simTests());edl.optTests();edl.explainTests();edl.cornerTests();
fprintf('PASS: distribution diagnostics, clocks, traces, CTMC and DTMC.\n');
%% Operator precedence, vectorization, invalid syntax and nonfinite data.
assert(edl.expr('2**3^2 + -2^2 + 2^-2',struct())==508.25);
assert(isequal(edl.expr('where(q>=2,max(q,3),-1)',struct('q',[1;2;4])),[-1;3;4]));
bad={'unknown(1)','1/0','sqrt(-1)','x;1','1<2<3','x(1)','2 +','log(0)','1,2','sin(0,1)'};
for j=1:numel(bad),reject(@()edl.expr(bad{j},struct()));end
tmp=tempname;mkdir(tmp);c=onCleanup(@()rmdir(tmp,'s'));
%% Full model round trips, fixed scenarios, reproducibility, independent check seeds.
for j=1:15
    m=edl.model(j);
    q=edl.model(edl.encode(m));
    o=EngineeringDecisionLab(q,'optimize');
    assert(o.feasible && o.result.run.seed==m.seed+1 && ~isempty(edl.report(o)));
    assert(~isempty(edl.interpret(o)));
    switch j
        case 1,assert(o.result.x.k==2 && abs(o.result.metrics.availability-.810796643624864)<1e-10);
        case 2,assert(o.result.x.panels==2 && ~o.certified);
        case 3,assert(o.result.x.capacity==4);
        case 4,assert(abs(o.result.metrics.uptime-(.8+.2*.5^24))<1e-11);
        case 5,assert(abs(o.result.x.x-200/3)<1e-4);
        case 6,assert(~o.result.analytic);
        case {7,8,9},a=[48 33 24];assert(abs(o.result.objective-a(j-6))<1e-8);
        case 10,assert(abs(o.result.objective-38)<1e-6);
        case 11,assert(abs(o.result.objective-100)<1e-6);
        case 12,assert(~o.certified && abs(o.result.x.stock-110)<=6);
        case 13,assert(~o.result.analytic);
        case 14,assert(o.result.x.x==5);
        case 15,assert(o.result.x.k==1 && abs(o.result.objective-179.50704225)<1e-7);
    end
    savedFolder=edl.exportRun(o,tmp);
    q=edl.model(fullfile(savedFolder,'result.json'));
    assert(strcmp(q.title,m.title) && isfile(fullfile(savedFolder,'report.html')));
    if ~isempty(q.scenarios)
        a=edl.solve(q,'compare'); assert(numel(a.rows)==numel(q.scenarios));
        assert(numel(unique([a.rows.seed]))==numel(a.rows));
        edl.exportRun(a,tmp);
    end
    fprintf('PASS: %02d [%s] objective %.8f\n',j,o.search.method,o.result.objective);
end
m=edl.model(2);m.paired=true;a=edl.solve(m,'compare');
assert(numel(unique([a.rows.seed]))==1);
q=m;q.scenarios(2).values=q.scenarios(1).values;a=edl.solve(q,'compare');
assert(isequal(a.rows(2).difference.margin,[0 0 0]));
m=edl.model(1);m.horizon='steady';a=edl.solve(m);
assert(a.result.x.k==3 && isempty(a.result.attainment));
m=edl.model(3);m.horizon='steady';a=edl.solve(m);assert(a.result.x.capacity==5);
m=edl.model(1);a=edl.sweep(m,'threshold',[.75 .8 .812 .99]);
assert(isequal([a.rows.feasible],logical([1 1 1 0])) && isequal(arrayfun(@(v)v.x.k,a.rows(1:3)),[1 2 3]));
edl.exportRun(a,tmp);
m.chance.metric='availability';m.chance.cutoff=.8;m.chance.required=.95;
a=edl.solve(m);assert(~a.feasible&&~a.certified&&a.result.probability.lower<.95);
m=edl.model(2);m.stopping.mode='sequential';m.stopping.metric='risk';
m.stopping.range=[0 1];m.stopping.batch=100;m.stopping.maxRuns=1000;m.precision=.1;
a=edl.solve(m);b=edl.solve(m);
assert(a.result.run.n==300 && isequal(a.result.run.samples,b.result.run.samples));
assert(~any(a.pilot.seeds==a.result.run.seed));
m.precision=.00001;a=edl.solve(m);assert(a.result.run.n==1000 && strcmp(a.pilot.reason,'pilot cap'));
m=edl.model(12);a=edl.noise(m,[100 200],[703 805]);assert(numel(a.rows)==4);
edl.exportRun(a,tmp);
m=edl.model(4);m.matrix(1,1)=.5;reject(@()edl.solve(m));
m=edl.model(6);m.events(1).shape=-1;reject(@()edl.solve(m));
m=edl.model(5);m.constraints={'0<x<4'};reject(@()edl.solve(m));
m=edl.model(14);m.callback='arbitrary';reject(@()edl.solve(m));
r11=ECG_Week11(false);assert(r11.kExact==1&&abs(r11.exact21-.214073)<1e-6);
r12=ECG_Week12(false);assert(r12.kWindow==2 && r12.kSteady==3);
o=CustomODE();edl.exportRun(o,tmp);
assert(isequal(saved,rng),'Unexpected RNG change.');
fprintf('PASS: round trips, reporting, precision, probability, sensitivity, noise and input checks.\n');
%% Model exchange, integer normalization and validation regressions.
m=edl.model(4);m.constants.p=.1;m.matrix={'1-p','p';.4,.6};
q=edl.model(edl.encode(m));z=edl.solve(q,'evaluate');
assert(abs(z.result.metrics.uptime-(.8+.2*.5^24))<1e-11);
dest=edl.exportRun(z,tmp);
for item={'result.json','model.json'}
    q=edl.model(fullfile(dest,item{1}));ex=edl.exact(q,struct());
    assert(abs(ex.uptime-z.result.metrics.uptime)<1e-11);
end
m=edl.model(2);m.seed=uint32(2^32-1);z=edl.solve(m,'compare');
assert(isequal([z.rows.seed],0:2:8));
m=edl.model(1);m.constants.life=uint8(8);m.baseline.k=uint8(2);
z=edl.solve(m,'evaluate');assert(abs(z.result.metrics.availability-.810796643624864)<1e-10);
m=edl.model(14);m.objective2='where(x>=5,x,0)';m.threshold=5;
z=edl.solve(m);assert(z.feasible&&z.result.x.x==5);
m.objective2='x>=5';reject(@()edl.model(m));
m=edl.model(2);m.metrics.margin='0.8';m.threshold=.8;m.runs=10000;
z=edl.solve(m,'evaluate');
assert(z.result.metrics.margin==.8&&isempty(z.result.supported)&&z.pilot.degenerate);
m=edl.model(1);m.events(2).name=m.events(1).name;reject(@()edl.model(m));
m=edl.model(2);m.random.G={'normal',100,0};reject(@()edl.model(m));
m=edl.model(14);m.metrics.loss='unknown+1';reject(@()edl.model(m));
m=edl.model(1);reject(@()edl.sweep(m,'repair',[1 2i]));
m=edl.model(4);m.initial=2;reject(@()edl.model(m));
m=edl.model(12);reject(@()edl.noise(m,100,[703 -1]));
m=edl.model(14);m.scenarios=m.scenarios(1);q=edl.model(edl.encode(m));
z=edl.solve(q,'compare');assert(isequal(edl.chartOptions(z),{'Means'}));
m=edl.model(1);z=edl.solve(m,'evaluate');[modes,selected]=edl.chartOptions(z,'trace');
assert(strcmp(selected,'Trace')&&~any(strcmp(modes,'Search')));
assert(isequal(saved,rng),'Regression tests changed the caller RNG.');
fprintf('PASS: model exchange, typed seeds, nested conditions, validation and plot choices.\n');
if withUI
    edl.courseTests();
    uiCounts=edl.uiTests(tmp);
    assert(uiCounts.models==15 && uiCounts.studies>=55 && uiCounts.redraws>=194 && uiCounts.png==2);
    fprintf('PASS: app execution and nonblank chart images verified.\n');
    %% Verify standalone plots in the same environment. Close only our figures.
    [~,fig11]=ECG_Week11(true);guard11=onCleanup(@()delete(fig11));
    [~,fig12]=ECG_Week12(true);guard12=onCleanup(@()delete(fig12));
    assert(isgraphics(fig11,'figure')&&isgraphics(fig12,'figure'));
    [output,figs]=ECG_Sensitivity(tmp);guardFigures=onCleanup(@()delete(figs));
    for file={'baseline.csv','target_limits.csv','fleet_limits.csv','01_availability.fig',...
            '01_availability.png','02_decisions.fig','02_decisions.png','ECG_sensitivity_figures.pdf'}
        info=dir(fullfile(output,file{1}));
        assert(isscalar(info)&&info.bytes>0,'Missing graphics study output %s',file{1});
    end
    for name={'01_availability.png','02_decisions.png'}
        bitmap=imread(fullfile(output,name{1}));
        assert(max(bitmap(:))>min(bitmap(:)) && size(bitmap,1)>200 && size(bitmap,2)>400);
    end
    clear guard11 guard12 guardFigures
    fprintf('PASS: MATLAB components, callbacks and native chart export.\n');
end
fprintf('PASS: all selected tests completed in %.2f seconds.\n',toc(t));
end
function reject(f)
failed=false;
try,f();catch,failed=true;end
assert(failed,'Invalid model was accepted.');
end
