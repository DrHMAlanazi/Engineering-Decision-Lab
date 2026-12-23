function counts=uiTests(tmp)
%% Exercise the app's actual callbacks and data, using temporary files.
%% On MATLAB this constructs native widgets and exports the selected axes.
%% It does not click OS file choosers or acknowledge confirmation dialogs.
[f,u]=edl.app(false);guard=onCleanup(@()delete(f));
native=~exist('OCTAVE_VERSION','builtin');
assert(numel(u.pages)==7 && numel(u.picker.Items)==15);
for i=1:7,u.tabs.SelectedTab=u.pages{i};drawnow;end
assert(isempty(u.last())&&strcmp(u.exportButton.Enable,'off'));
assert(strcmp(u.home.panel.Visible,'on')&&strcmp(u.home.resume.Enable,'off'));
assert(isempty(u.fields.title.Value)&&numel(u.home.cards)==15);
u.home.start();assert(strcmp(u.home.choices.Visible,'on'));u.home.home();
h=u.home.cards{1};cb=h.ButtonPushedFcn;cb(h,[]);
assert(strcmp(u.home.panel.Visible,'off')&&~isempty(u.fields.title.Value));
u.goHome();assert(strcmp(u.home.resume.Enable,'on'));u.resume();
assert(strcmp(u.explainButton.Enable,'off'));
%% A custom linear study is entered from an empty form and restored after a JSON round trip.
[w,a]=u.start('linear');guardW=onCleanup(@()discardEditor(w));
assert(isempty(a.coefX.Value)&&isempty(a.coefY.Value)&&isempty(a.planX.Value));
a.title.Value='Synthetic two-variable study';
a.names.Data={'A','0','';'B','0',''};
a.coefX.Value='3';a.coefY.Value='2';a.sense.Value='max';
a.constraints.Data={'Hours','1','1','<=','6','';'Parts','2','1','<=','9','10'};
a.planX.Value='4';a.planY.Value='2';
for k=1:6,a.next();end
assert(a.step()==7&&size(a.vertices.Data,1)==4);
[m,r]=a.solve();assert(r.bestScore==15&&~r.planFeasible&&r.alternate.planFeasible&&r.delta==1);
a.accept();o=u.last();assert(abs(o.result.objective-15)<1e-7&&isfield(o,'corners'));
assert(~isempty(o.corners.alternate)&&~isempty(u.details.Value));
assert(strcmp(u.chart.Value,'Feasible region'));
selectItem(u.chart,'Revised region');
[~,shared]=edl.interpret(o);assert(contains(shared,'+1')&&~contains(shared,m.title));
assert(isfile(fullfile(u.export(tmp),'report.html')));
saved=edl.model(edl.encode(m));u.load(saved);[w2,a2]=u.reopen();
guardW2=onCleanup(@()discardEditor(w2));
[~,r2]=a2.solve();assert(isequal(r2.scores,r.scores)&&r2.alternate.bestScore==16);
clear guardW2 guardW
[w3,a3]=edl.newStudy([],false,saved.labStudy);
guardW3=onCleanup(@()discardEditor(w3));
a3.coefY.Value='4';[~,r3]=a3.solve();assert(r3.bestScore==24);clear guardW3
counts=struct('models',0,'studies',0,'redraws',0,'png',0);
for i=1:15
    selectItem(u.picker,i);
    m=edl.model(i);q=u.collect();
    assert(strcmp(m.title,q.title)&&strcmp(m.horizon,q.horizon)&&isequal(m.baseline,q.baseline));
    u.preview([],[]);assert(~isempty(u.details.Value)&&isempty(u.last()));
    u.run('evaluate');r=u.last();assert(isequal(r.result.x,m.baseline));
    counts.studies=counts.studies+1;
    u.run('optimize');r=u.last();
    assert(r.feasible&&strcmp(q.title,r.model.title)&&strcmp(u.exportButton.Enable,'on'));
    counts.models=counts.models+1;counts.studies=counts.studies+1;
    counts.redraws=counts.redraws+visitCharts(u);
    if ~isempty(m.scenarios)
        u.run('compare');r=u.last();assert(numel(r.rows)==numel(m.scenarios));
        counts.studies=counts.studies+1;
        counts.redraws=counts.redraws+visitCharts(u);
    end
    if ~isempty(m.events)||~isempty(m.matrix)
        u.run('trace');r=u.last();
        assert(strcmp(u.chart.Value,'Trace')&&~isempty(r.result.run.trace));
        counts.studies=counts.studies+1;
    end
    fprintf('PASS: app model %02d / %s\n',i,q.title);
end
%% Check both ECG horizons and the full data-to-plot path.
selectItem(u.picker,1);u.run('optimize');r=u.last();assert(r.result.x.k==2);
assert(strcmp(u.explainButton.Enable,'on'));
[exwin,view]=u.explain([],[]);
assert(isequal(view.tabs.SelectedTab,view.local)&&~isempty(view.brief.Value));
assert(isequal(view.preview.Value,view.copilotText.Value)&&strcmp(view.send.Enable,'on'));
assert(isequaln(u.last(),r));
selectItem(u.fields.horizon,'steady');assert(isempty(u.last()));
assert(~isgraphics(exwin)&&strcmp(u.explainButton.Enable,'off'));
u.run('optimize');r=u.last();assert(r.result.x.k==3);
u.run('sweep');r=u.last();
assert(isequal([r.rows.feasible],logical([1 1 1 1 0])));
counts.studies=counts.studies+3;
if native
    dest=u.export(tmp);pic=imfinfo(fullfile(dest,'chart.png'));
    pixels=imread(fullfile(dest,'chart.png'));
    assert(nnz(max(pixels,[],3)-min(pixels,[],3)>30)>20,'Plot contains no colored data.');
    assert(pic.Width>0&&pic.Height>0&&isfile(fullfile(dest,'sweep.csv')));
    counts.png=counts.png+1;
end
selectItem(u.grid,'[1.9,2]');assert(isempty(u.last()));
assert(strcmp(u.exportButton.Enable,'off'));expectError(@()u.export(tmp));
selectItem(u.fields.horizon,'window');u.warm([],[]);q=u.collect();
assert(numel(q.scenarios)==3&&q.scenarios(2).warmup==q.duration&&q.scenarios(3).duration==2*q.duration);
selectItem(u.paired,true);u.run('compare');r=u.last();assert(numel(unique([r.rows.seed]))==1);
counts.studies=counts.studies+1;
%% Edit numerical inputs, reject an invalid edit, round-trip notes and model settings.
[win,editor]=u.edit([],[]);
if native,closeEditor=onCleanup(@()discardEditor(win));end
data=editor.table.Data;
row=find(strcmp(data(:,1),'repair'),1);data{row,3}=1.9;
ix=find(strcmp(data(:,1),'k'),1);data{ix,3}=4;editor.table.Data=data;
expectError(@()editor.apply([],[]));q=u.collect();assert(q.constants.repair==2);
data{ix,3}=2;editor.table.Data=data;editor.apply([],[]);
if native,assert(~isvalid(win));end
q=u.collect();assert(q.constants.repair==1.9&&q.baseline.k==2&&isempty(u.last()));
selectItem(u.fields.notes,{'EE703';'فحص إعادة الفتح'});
dest=fullfile(tmp,'user_model.json');u.save(dest);u.new([],[]);assert(strcmp(u.home.choices.Visible,'on'));u.resume();
u.load(dest);q=u.collect();assert(strcmp(q.notes,['EE703' newline 'فحص إعادة الفتح'])&&q.baseline.k==2);
u.run('evaluate');counts.studies=counts.studies+1;
selectItem(u.fields.constants,{'{'});
expectError(@()u.run('evaluate'));assert(isempty(u.last()));
selectItem(u.picker,12);u.run('noise');r=u.last();
assert(strcmp(r.action,'noise')&&strcmp(u.chart.Value,'Noise')&&numel(r.rows)>=3);
counts.studies=counts.studies+1;
selectItem(u.picker,4);expectError(@()u.run('sweep'));assert(isempty(u.last()));
m=edl.model(4);m.constants.p=.1;m.matrix={'1-p','p';.4,.6};u.load(m);
u.run('evaluate');r=u.last();assert(abs(r.result.metrics.uptime-(.8+.2*.5^24))<1e-11);
counts.studies=counts.studies+1;
selectItem(u.picker,14);u.run('evaluate');assert(strcmp(u.chart.Value,'Value'));
counts.studies=counts.studies+1;
if native
    dest=u.export(tmp);pic=imfinfo(fullfile(dest,'chart.png'));
    pixels=imread(fullfile(dest,'chart.png'));
    assert(nnz(max(pixels,[],3)-min(pixels,[],3)>30)>20,'Plot contains no colored data.');
    assert(pic.Width>0&&pic.Height>0&&isfile(fullfile(dest,'samples.csv')));
    counts.png=counts.png+1;
end
fprintf('PASS: callbacks for %d models, %d studies, %d chart selections, %d native PNG exports.\n',...
    counts.models,counts.studies,counts.redraws,counts.png);
end
function discardEditor(w)
if isvalid(w),delete(w);end
end
function selectItem(h,v)
h.Value=v;cb=h.ValueChangedFcn;cb(h,[]);
end
function total=visitCharts(u)
assert(~isempty(edl.interpret(u.last())));
total=0;views=u.chart.Items;keys=u.metric.Items;
for a=1:numel(views)
    selectItem(u.chart,views{a}); total=total+1;
    if strcmp(u.metric.Enable,'on')
        for b=1:numel(keys)
            selectItem(u.metric,keys{b});total=total+1;
        end
    end
end
drawnow;
end
function expectError(cb)
failed=false;
try,cb();catch,failed=true;end
assert(failed,'Expected this operation to fail.');
end
