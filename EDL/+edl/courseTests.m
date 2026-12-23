function courseTests()
%% Independent synthetic data exercise all paths and the transfer callback.
received=[];[w,u]=edl.courseStudy(@receive,false);
guard=onCleanup(@()closeIfOpen(w)); %#ok<NASGU>
f=u.fields;reject(u.collect);
f.title.Value='اختبار مسألة من الصفر';f.variables.Data={'x','0','7','int','2'};
f.constants.Data={'a','3';'b','2'};f.metrics.Data={'gain','a*x+b','8'};
f.sense.Value='max';f.constraints.Data={'x','<=','5'};
m=u.preview();assert(strcmp(m.objective,'gain')&&m.references.gain==8&&~isempty(u.review.Value));
r=edl.solve(m,'optimize');assert(r.feasible&&r.result.x.x==5&&r.result.objective==17);
f.constants.Data={'a','3';'a','4'};reject(u.collect);
f.constants.Data={'',''};f.variables.Data={'','','','real',''};
f.constraints.Data={'','<=',''};f.kind.Value='mc';u.switchMode([],[]);
f.random.Data={'u','uniform','2','3';'v','exp','1',''};f.runs.Value='40';
f.metrics.Data={'total','u+v',''};m=u.collect();r=edl.solve(m,'evaluate');
assert(m.runs==40&&isempty(fieldnames(m.variables))&&r.result.objective>=2);
f.kind.Value='dtmc';u.switchMode([],[]);f.constants.Data={'p','0.25'};
f.steps.Value='2';f.initial.Value='0';f.matrix.Value={'1-p p';'0 1'};
f.metrics.Data={'active','state==1',''};m=u.collect();r=edl.solve(m,'evaluate');
assert(isempty(fieldnames(m.random))&&abs(r.result.objective-7/16)<1e-12);
f.matrix.Value={'1 p';'0 1'};reject(u.collect);
f.kind.Value='events';u.switchMode([],[]);f.duration.Value='4';
f.states.Data={'q','0','1'};f.events.Data={'arrival','fixed','q==0','1','','q=q+1'};
f.metrics.Data={'active','q',''};m=u.collect();r=edl.solve(m,'evaluate');
assert(isempty(m.matrix)&&isempty(fieldnames(m.random))&&r.result.objective==.75);
f.events.Data={'arrival','rate','q==0','p','','q=q+1'};u.accept();
assert(strcmp(received.events.clock,'rate')&&isequal(received.states.q,[0 1]));
fprintf('PASS: blank course form, validation, optimization, Monte Carlo, DTMC, events and transfer.\n');
    function receive(model)
        received=model;
    end
end

function reject(fn)
failed=false;
try,fn();catch,failed=true;end
assert(failed,'Invalid study accepted.');
end

function closeIfOpen(w)
if isgraphics(w),delete(w);end
end
