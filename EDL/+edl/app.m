function [f,api]=app(show)
%% MATLAB app. The controller also supports repeatable tests without native dialogs.
if nargin<1,show=true;end
base=fileparts(fileparts(mfilename('fullpath')));
files=dir(fullfile(base,'models','*.json'));
names=cell(1,numel(files)); paths=names;
for j=1:numel(files)
    paths{j}=fullfile(files(j).folder,files(j).name);
    v=edl.model(paths{j});names{j}=sprintf('%02d   %s',j,v.title);
end
ink=[.07 .18 .26];teal=[.015 .43 .39];pale=[.94 .97 .975];white=[1 1 1];
f=uifigure('Name','Engineering Decision Lab   |   EE703','Visible','off',...
    'Position',[40 40 1210 765],'Color',pale,'AutoResizeChildren','off','Scrollable','on');
%% Keep controls readable when the browser gives the app a small viewport.
canvas=uipanel(f,'BorderType','none','BackgroundColor',pale,'Scrollable','off');
fitCanvas([],[]);f.SizeChangedFcn=@fitCanvas;
studio=uipanel(canvas,'Units','normalized','Position',[0 0 1 1],'BorderType','none','Visible','off');
root=uigridlayout(studio,[4 1],'RowHeight',{50,40,'1x',32},'BackgroundColor',pale,...
    'Padding',[14 10 14 10],'RowSpacing',7);
head=uigridlayout(root,[1 3],'ColumnWidth',{245,'1x',155},'BackgroundColor',ink,'Padding',[14 5 14 5]);
label(head,'ENGINEERING  /  DECISION LAB',15,white);
caption=label(head,'',17,white);caption.HorizontalAlignment='center';
button(head,'الرئيسية',@showHome,teal);
tools=uigridlayout(root,[1 8],'ColumnWidth',{'1x',72,86,73,100,103,97,112},'Padding',[0 0 0 0],'BackgroundColor',pale);
pick=uidropdown(tools,'Items',names,'ItemsData',1:numel(names),'Value',1,'ValueChangedFcn',@choose);
button(tools,'جديد',@newModel,ink);button(tools,'استيراد',@openFile,ink);
button(tools,'حفظ',@saveFile,ink);
reopen=button(tools,'تعديل المسألة',@reopenLinear,ink);reopen.Enable='off';
button(tools,'تقييم ثابت',@(~,~)runStudy('evaluate'),teal);
button(tools,'الأمثلية',@(~,~)runStudy('optimize'),teal);
exportTop=button(tools,'تصدير النتيجة',@saveReport,ink);
tabs=uitabgroup(root);
tabNames={'1   النموذج','2   المحاكاة','3   التحقق','4   التجارب','5   التحليل','6   الأمثلية','7   النتائج'};
pages=cell(1,7);
for j=1:7,pages{j}=uitab(tabs,'Title',tabNames{j},'BackgroundColor',white);end
status=label(root,'',13,ink);
current=[]; last=[]; dirty=false; oldIndex=1; fields=struct();
%% Model metadata, governing equations and decision structure.
g=layout(pages{1},{'1x','1x','1x'},{28,33,24,'1x',24,'1x',24,'1x'});
span(label(g,'حرّر الحقول المركبة بصيغة JSON أو عدّل القيم من الجدول.',14,teal),1,[1 2]);
span(button(g,'جدول القيم والحدود',@editValues,teal),1,3);
fields.title=span(uieditfield(g,'text','ValueChangedFcn',@changed),2,[1 3]);
box(g,3,1,'وصف المسألة وحدود النظام','description');
box(g,3,2,'الافتراضات','assumptions');box(g,3,3,'الوحدات','units');
box(g,5,1,'متغيرات القرار   variables','variables');box(g,5,2,'الثوابت   constants','constants');
box(g,5,3,'القيم الأساسية   baseline','baseline');
box(g,7,1,'القوانين الحاكمة','laws');box(g,7,2,'المقاييس   metrics','metrics');
box(g,7,3,'المدخلات العشوائية   random','random');
%% Simulation settings. Only one dynamic representation may be active.
g=layout(pages{2},{'1x','1x','1x','1x'},{30,24,32,24,32,24,'1x',24,'1x'});
span(label(g,'اترك الأحداث والمصفوفة فارغتين للمعادلات المباشرة. اختر أحدهما للنماذج الديناميكية.',14,teal),1,[1 4]);
nums={'duration','warmup','steps','initial','runs','seed','confidence','precision'};
titles={'زمن القياس','الإحماء','خطوات ماركوف','الحالة الابتدائية لماركوف','تكرارات التحقق','البذرة','مستوى الثقة','نصف العرض المستهدف'};
for j=1:8
    row=2+2*floor((j-1)/4); col=1+mod(j-1,4);
    span(label(g,titles{j},13,ink),row,col);
    fields.(nums{j})=span(uieditfield(g,'numeric','ValueChangedFcn',@changed),row+1,col);
end
box(g,6,[1 2],'الحالات   states','states');box(g,6,[3 4],'مصفوفة الانتقال   matrix','matrix');
box(g,8,[1 2],'الأحداث   events','events');box(g,8,[3 4],'التوقف   fixed / sequential','stopping');
%% Verification and experiments.
g=layout(pages{3},{'1x','1x'},{25,'1x',25,'1x',42});
box(g,1,1,'مرجع التحقق وافتراضات الصلاحية','validation');box(g,3,1,'قيم مرجعية   references','references');
span(label(g,'المسار اليدوي ومبررات اختيار الطريقة وحدود الاستنتاج',13,ink),1,2);
fields.notes=span(uitextarea(g,'ValueChangedFcn',@changed),[2 4],2);
span(button(g,'عرض الصياغة الرياضية',@preview,ink),5,1);
traceButton=span(button(g,'فحص مسار الأحداث',@(~,~)runStudy('trace'),teal),5,2);
g=layout(pages{4},{'1x','1x'},{30,25,'1x',40,27,35,40});
span(label(g,'الصف الأول هو المرجع. غيّر عاملًا واحدًا لعزل أثره.',14,teal),1,1);
pairBox=span(uicheckbox(g,'Text','عينات مقترنة بأرقام عشوائية مشتركة','ValueChangedFcn',@changed),1,2);
box(g,2,[1 2],'السيناريوهات   scenarios','scenarios');
warmButton=span(button(g,'توليد تجربة الإحماء وطول التشغيل',@warmDesign,ink),4,1);
span(button(g,'مقارنة السيناريوهات',@(~,~)runStudy('compare'),teal),4,2);
span(label(g,'اسم ثابت أو threshold',13,ink),5,1);
span(label(g,'قيم تحليل الحساسية   [1.8,1.9,2]',13,ink),5,2);
param=span(uieditfield(g,'text','ValueChangedFcn',@gridChanged),6,1);gridVals=span(uieditfield(g,'text','ValueChangedFcn',@gridChanged),6,2);
span(button(g,'تحليل الحساسية وإعادة الأمثلية لكل قيمة',@(~,~)runStudy('sweep'),teal),7,[1 2]);
%% Output and diagnostic plots.
g=layout(pages{5},{'1x','1x','1x'},{36,'1x',120});
metric=uidropdown(g,'Items',{'metric'},'ValueChangedFcn',@redraw);
chart=uidropdown(g,'Items',{'Convergence'},'ValueChangedFcn',@redraw);
button(g,'دراسة ضوضاء البحث',@(~,~)runStudy('noise'),ink);
%% MATLAB Online may have no usable WebGL context. Use a server-side chart there.
onlineImage=~exist('OCTAVE_VERSION','builtin') && isfolder('/MATLAB Drive') && usejava('jvm');
if onlineImage
    ax=span(uiimage(g,'ScaleMethod','fit'),2,[1 3]);
else
    ax=span(uiaxes(g),2,[1 3]);
end
brief=span(uitextarea(g,'Editable','off','FontSize',13),3,[1 3]);
%% Optimization.
g=layout(pages{6},{'1x','1x','1x'},{26,33,26,33,25,'1x',25,'1x',40});
for j=1:2
    row=1+(j-1)*2;key={'objective','objective2'};sid={'sense','sense2'};
    if j==1,ttl='الهدف الرئيسي';else,ttl='المؤشر المقيّد الاختياري';end
    span(label(g,ttl,13,ink),row,1);span(label(g,'الاتجاه   min / max',13,ink),row,2);
    fields.(key{j})=span(uieditfield(g,'text','ValueChangedFcn',@changed),row+1,1);
    fields.(sid{j})=span(uidropdown(g,'Items',{'min','max'},'ValueChangedFcn',@changed),row+1,2);
end
span(label(g,'أفق القرار   window / steady',13,ink),1,3);
fields.horizon=span(uidropdown(g,'Items',{'window','steady'},'ValueChangedFcn',@changed),2,3);
span(label(g,'الحد الإلزامي للمؤشر الثاني',13,ink),3,3);
fields.threshold=span(uieditfield(g,'text','ValueChangedFcn',@changed),4,3);
box(g,5,[1 2],'القيود   >=   <=   ==   أو هامش غير سالب','constraints');box(g,5,3,'إعدادات البحث   search','search');
box(g,7,[1 2],'قيد احتمالي اختياري. اترك اسم المقياس فارغًا لتعطيله.','chance');
span(label(g,'طرق البحث المتاحة',13,ink),7,3);
span(uitextarea(g,'Editable','off','Value',{'auto    اختيار تلقائي','enumerate    حصر كامل','linear    نموذج خطي','de    تطور تفاضلي','hybrid    بحث وتحسين محلي'}),8,3);
span(button(g,'البحث وإعادة التحقق بعينة مستقلة',@(~,~)runStudy('optimize'),teal),9,[1 3]);
g=layout(pages{7},{'1x',169,145,130},{38,'1x'});
resultTitle=label(g,'التقرير',15,ink);
explainer=[];
explainButton=button(g,'تفسير النتائج',@explainResult,teal);
button(g,'الرسم والتحليل',@(~,~)goPlot(),ink);
exportBottom=button(g,'تصدير',@saveReport,teal);
details=span(uitextarea(g,'Editable','off','FontSize',14),2,[1 4]);
plain={'description','units','laws','assumptions','notes','validation'};
objects={'variables','constants','baseline','random','metrics','states','events','matrix','stopping','references','scenarios','constraints','search','chance'};
singles={'title','objective','objective2','sense','sense2','horizon'};
%% The gallery owns startup. Examples enter the workspace only after a selection.
wizard=[];explainButton.Enable='off';exportTop.Enable='off';exportBottom.Enable='off';
gallery=edl.gallery(canvas,names,@example,@beginStudy,@openFile,@returnToStudy);
f.CloseRequestFcn=@closeApp;
api=struct('collect',@collect,'run',@runStudy,'load',@loadCustom,'last',@getLast,'axes',ax);
api.fields=fields;api.metric=metric;api.chart=chart;api.tabs=tabs;api.pages=pages;
api.picker=pick;api.param=param;api.grid=gridVals;api.paired=pairBox;
api.save=@writeModel;api.export=@writeReport;api.preview=@preview;api.warm=@warmDesign;
api.explainButton=explainButton;api.explain=@explainResult;
api.new=@newModel;api.edit=@editValues;api.details=details;api.exportButton=exportTop;
api.home=gallery;api.start=@beginStudy;api.goHome=@showHome;api.resume=@returnToStudy;
api.acceptLinear=@acceptLinear;api.acceptCourse=@acceptCourse;api.reopen=@reopenLinear;
f.UserData=api;
if show,f.Visible='on';end

    function fitCanvas(~,~)
        dims=f.Position;
        canvas.Position=[1 1 max(1080,dims(3)-2) max(690,dims(4)-2)];
    end
    function closeApp(~,~)
        if ~isempty(wizard)&&isgraphics(wizard)
            figure(wizard);return
        end
        if mayDiscard(),closeExplanation();delete(f);end
    end
    function closeExplanation()
        if ~isempty(explainer)&&isgraphics(explainer),delete(explainer);end
        explainer=[];
    end
    function [window,view]=explainResult(~,~)
        window=[];view=[];
        if isempty(last),return;end
        closeExplanation();
        try
            snapshot=last;snapshot.traceSelected=strcmp(chart.Value,'Trace');
            [window,view]=edl.explainWindow(snapshot,show);explainer=window;
        catch ex,warn(ex);end
    end
    function loadCustom(src)
        m=edl.model(src);
        pick.ItemsData=[];pick.Items=[names {['•   ' m.title]}];
        pick.ItemsData=1:numel(pick.Items);oldIndex=numel(pick.Items);pick.Value=oldIndex;
        pick.UserData=m;populate(m);
    end

    function out=getLast()
        out=last;
    end
    function box(parent,r,c,titleText,k)
        span(label(parent,titleText,13,ink),r,c);
        fields.(k)=span(uitextarea(parent,'FontSize',13,'ValueChangedFcn',@changed),r+1,c);
    end
    function populate(m)
        [~,serializable]=edl.encode(m);
        current=m;pairBox.Value=m.paired;
        reopen.Enable=onOff(isfield(m,'labStudy'));
        for a=1:numel(plain),k=plain{a};fields.(k).Value=linesOf(m.(k));end
        for a=1:numel(objects)
            k=objects{a};
            fields.(k).Value=linesOf(pretty(serializable.(k)));
        end
        for a=1:numel(nums),k=nums{a};fields.(k).Value=m.(k);end
        for a=1:numel(singles),k=singles{a};fields.(k).Value=m.(k);end
        if isempty(m.threshold),fields.threshold.Value='';else,fields.threshold.Value=sprintf('%.17g',m.threshold);end
        ks=fieldnames(m.constants);param.Value='';gridVals.Value='';
        if isfield(m.constants,'repair')
            param.Value='repair';gridVals.Value='[1.8,1.9,1.96195,2,2.1]';
        elseif ~isempty(ks)
            param.Value=ks{1};gridVals.Value=defaultGrid(m.constants.(ks{1}));
        elseif ~isempty(m.objective2)
            param.Value='threshold';gridVals.Value=defaultGrid(m.threshold);
        end
        updateActions();
        caption.Text=m.title;tabs.SelectedTab=pages{1};dirty=false;resetOutput();
        returnToStudy([],[]);
        status.Text='عدّل النموذج أو شغّل التقييم والأمثلية مباشرة. راجع الوحدات والافتراضات قبل اعتماد أي قرار.';
    end
    function m=collect()
        m=current;m.paired=pairBox.Value;
        for a=1:numel(plain),k=plain{a};m.(k)=textOf(fields.(k));end
        for a=1:numel(objects)
            k=objects{a};
            try,m.(k)=jsondecode(textOf(fields.(k)));
            catch ex,error('EDL:JSON','%s  |  %s',k,ex.message);end
        end
        for a=1:numel(nums),k=nums{a};m.(k)=fields.(k).Value;end
        for a=1:numel(singles),k=singles{a};m.(k)=fields.(k).Value;end
        txt=strtrim(fields.threshold.Value);
        if isempty(txt),m.threshold=[];else,m.threshold=str2double(txt);end
        if isstruct(m.metrics)&&isfield(m.stopping,'metric')&&isfield(m.stopping,'mode')&&strcmp(m.stopping.mode,'fixed')&&~isfield(m.metrics,m.stopping.metric)
            symbols=fieldnames(m.metrics);if ~isempty(symbols),m.stopping.metric=symbols{1};end
        end
        m=edl.model(m);
    end
    function changed(~,~)
        %% A direct change can invalidate the saved geometry and candidate.
        if isfield(current,'labStudy')
            current=rmfield(current,'labStudy');reopen.Enable='off';
        end
        dirty=true;caption.Text=fields.title.Value;resetOutput();updateActions();
        status.Text='تغيّر النموذج. أعد التشغيل لتحديث النتائج.';
    end
    function updateActions()
        hasEvents=~isempty(regexprep(textOf(fields.events),'[\s\[\]]',''));
        hasMatrix=~isempty(regexprep(textOf(fields.matrix),'[\s\[\]]',''));
        traceButton.Enable=onOff(hasEvents||hasMatrix);warmButton.Enable=onOff(hasEvents);
    end
    function gridChanged(~,~)
        if ~isempty(last)&&strcmp(last.action,'sweep')
            resetOutput();status.Text='تغيّر نطاق الحساسية. أعد تشغيل الدراسة.';
        end
    end
    function resetOutput()
        closeExplanation();explainButton.Enable='off';last=[];
        if onlineImage
            ax.ImageSource='';ax.UserData=[];
        else
            legend(ax,'off');cla(ax,'reset');
        end
        brief.Value={''};details.Value={''};resultTitle.Text='التقرير';
        metric.Enable='off';chart.Enable='off';exportTop.Enable='off';exportBottom.Enable='off';
    end
    function yes=mayDiscard()
        yes=~dirty||~show||strcmp(uiconfirm(f,'تجاهل تعديلات النموذج غير المحفوظة؟','تعديلات غير محفوظة',...
            'Options',{'متابعة','إلغاء'},'DefaultOption',2,'CancelOption',2),'متابعة');
    end
    function choose(~,~)
        if ~mayDiscard(),pick.Value=oldIndex;return;end
        try
            idx=pick.Value;
            if idx>numel(paths),q=pick.UserData;else,q=edl.model(paths{idx});end
            populate(q);oldIndex=idx;
        catch ex
            pick.Value=oldIndex;warn(ex);
        end
    end
    function showHome(varargin)
        closeExplanation();studio.Visible='off';gallery.home();
        gallery.resume.Enable=onOff(~isempty(current));gallery.panel.Visible='on';
    end
    function returnToStudy(varargin)
        if isempty(current),return;end
        gallery.panel.Visible='off';studio.Visible='on';
    end
    function example(index)
        if ~mayDiscard(),return;end
        pick.Value=index;oldIndex=index;populate(edl.model(paths{index}));
    end
    function newModel(~,~)
        showHome();gallery.start();
    end
    function [window,controller]=beginStudy(kind)
        window=[];controller=[];
        if ~isempty(wizard)&&isgraphics(wizard)
            window=wizard;controller=wizard.UserData;
            if show,figure(wizard);end
            return
        end
        if ~mayDiscard(),return;end
        switch kind
            case 'linear'
                [window,controller]=edl.newStudy(@acceptLinear,show);
            case 'course'
                [window,controller]=edl.courseStudy(@acceptCourse,show);
        end
        wizard=window;
    end
    function [window,controller]=reopenLinear(varargin)
        window=[];controller=[];
        if ~isfield(current,'labStudy'),return;end
        if ~isempty(wizard)&&isgraphics(wizard)
            if show,figure(wizard);end
            return
        end
        [window,controller]=edl.newStudy(@acceptLinear,show,current.labStudy);
        wizard=window;
    end
    function acceptCourse(m)
        loadCustom(m);dirty=true;
        status.Text='تم إعداد الدراسة. راجع النموذج ثم اختر التقييم أو الأمثلية.';
    end
    function acceptLinear(m,r)
        assert(r.feasible&&r.bounded,'تعذّر نقل المسألة للحل.');
        loadCustom(m);dirty=true;
        runStudy('optimize');
    end
    function openFile(~,~)
        if ~mayDiscard(),return;end
        [name,path]=uigetfile('*.json');if isequal(name,0),return;end
        try,loadCustom(fullfile(path,name));catch ex,warn(ex);end
    end
    function [window,editor]=editValues(~,~)
        window=[];editor=[];
        try
            mm=collect(); cn=fieldnames(mm.constants);xn=fieldnames(mm.variables);
            rows=cell(numel(cn)+numel(xn),5);
            for a=1:numel(cn),key0=cn{a};rows(a,:)={key0,'constant',mm.constants.(key0),[],[]};end
            for a=1:numel(xn)
                key0=xn{a}; b=mm.variables.(key0);
                rows(a+numel(cn),:)={key0,b{3},mm.baseline.(key0),b{1},b{2}};
            end
            window=uifigure('Name','Model inputs','WindowStyle','modal','Visible','off','Position',[120 120 680 425]);
            panel=layout(window,{'1x'},{32,'1x',38});
            label(panel,'عدّل القيم والحدود ثم طبّق التغييرات. لا تتغير السيناريوهات المحفوظة.',13,ink);
            tbl=uitable(panel,'Data',rows,'ColumnName',{'Name','Type','Value','Lower','Upper'},...
                'ColumnFormat',{'char','char','numeric','numeric','numeric'},'ColumnEditable',[false false true true true]);
            button(panel,'تطبيق',@apply,teal);
            editor=struct('table',tbl,'apply',@apply);window.UserData=editor;
            if show,window.Visible='on';end
        catch ex,warn(ex);end
        function apply(~,~)
            try
                data=tbl.Data;
                for ii=1:numel(cn)
                    assert(isempty(data{ii,4})&&isempty(data{ii,5}),'Constants have no decision bounds.');
                    mm.constants.(cn{ii})=data{ii,3};
                end
                for ii=1:numel(xn)
                    jj=numel(cn)+ii;
                    mm.baseline.(xn{ii})=data{jj,3};
                    mm.variables.(xn{ii})={data{jj,4},data{jj,5},data{jj,2}};
                end
                if isfield(mm,'labStudy'),mm=rmfield(mm,'labStudy');end
                populate(edl.model(mm));dirty=true;delete(window);status.Text='طُبقت القيم. احفظ التعديلات أو أعد التشغيل.';
            catch problem,if show,uialert(window,problem.message,'Check values');else,rethrow(problem);end,end
        end
    end
    function saveFile(~,~)
        try
            collect();[name,path]=uiputfile('*.json','Save Model','MyModel.json');
            if isequal(name,0),return;end
            writeModel(fullfile(path,name));
        catch ex,warn(ex);end
    end
    function writeModel(path)
        m=collect();edl.writeText(path,edl.encode(m));dirty=false;
        if oldIndex>numel(paths),pick.UserData=m;pick.Items=[names {['•   ' m.title]}];pick.Value=oldIndex;end
        status.Text='تم حفظ النموذج.';
    end
    function dest=writeReport(parent)
        assert(~isempty(last),'Run a study before export.');
        redraw([],[]);drawnow;
        dest=edl.exportRun(last,parent,ax);status.Text=dest;
    end
    function saveReport(~,~)
        if isempty(last),uialert(f,'شغّل الدراسة أولًا.','تصدير');return;end
        parent=uigetdir(pwd);if isequal(parent,0),return;end
        try
            dest=writeReport(parent);uialert(f,dest,'تم التصدير','Icon','success');
        catch ex,warn(ex);end
    end
    function preview(~,~)
        try
            m=collect();resetOutput();details.Value=edl.formulation(m);resultTitle.Text='الصياغة الرياضية';tabs.SelectedTab=pages{7};
        catch ex,warn(ex);end
    end
    function warmDesign(~,~)
        try
            m=collect();assert(~isempty(m.events),'Use an event model.');
            if show&&~isempty(m.scenarios)&&~strcmp(uiconfirm(f,'استبدال السيناريوهات الحالية بتجربة زمنية؟','التجارب',...
                    'Options',{'متابعة','إلغاء'},'CancelOption',2),'متابعة'),return;end
            T=m.duration;w=m.warmup;sc=struct([]);
            for a=1:3
                sc(a).name=sprintf('Plan %d',a);sc(a).values=m.baseline;
                sc(a).duration=T*(1+(a==3));sc(a).warmup=w+T*(a==2);
            end
            fields.scenarios.Value=linesOf(pretty(sc));changed([],[]);
        catch ex,warn(ex);end
    end
    function runStudy(action)
        try
            resetOutput();m=collect();caption.Text=m.title;
            if show
                dlg=uiprogressdlg(f,'Title','Engineering Decision Lab','Message','الحساب والتحقق...','Indeterminate','on');
                cleanup=onCleanup(@()close(dlg));
            end
            switch action
                case 'sweep',obj=edl.sweep(m,strtrim(param.Value),jsondecode(gridVals.Value));
                case 'trace'
                    assert(~isempty(m.events)||~isempty(m.matrix),'Select an event model or a transition matrix for a trace.');
                    obj=edl.solve(m,'evaluate');
                otherwise,obj=edl.solve(m,action);
            end
            last=obj;reportLines=edl.report(obj);details.Value=reportLines;
            brief.Value=reportLines(1:min(9,numel(reportLines)));
            metric.Items=fieldnames(m.metrics)';metric.Value=metric.Items{1};
            [available,preferred]=edl.chartOptions(obj,action);
            chart.Items=available;chart.Value=preferred;chart.Enable=onOff(numel(available)>1);
            redraw([],[]);resultTitle.Text=[m.title '   /   ' action];tabs.SelectedTab=pages{7};
            exportTop.Enable='on';exportBottom.Enable='on';explainButton.Enable='on';
            status.Text=sprintf('اكتمل الحساب في %.3f ثانية. اختر تفسير النتائج لقراءة القرار أو افتح الرسم والتحليل.',obj.seconds);
            if show,clear cleanup;end
        catch ex
            if exist('cleanup','var'),clear cleanup;end
            resetOutput();
            if show,warn(ex);else,rethrow(ex);end
        end
    end
    function goPlot()
        tabs.SelectedTab=pages{5};
    end
    function redraw(~,~)
        if isempty(last),return;end
        metric.Enable=onOff(numel(metric.Items)>1&&~any(strcmp(chart.Value,{'Noise','Trace','Search'})));
        edl.plotRun(ax,last,metric.Value,chart.Value);
        if onlineImage && show,ax.ImageSource=ax.UserData;end
    end
    function warn(ex)
        status.Text=ex.message;if show,uialert(f,ex.message,'تعذر إكمال العملية');else,rethrow(ex);end
    end
end
function h=label(p,t,sz,color)
h=uilabel(p,'Text',t,'FontSize',sz,'FontWeight','bold','FontColor',color,'Interpreter','none');
end
function h=span(h,r,c)
h.Layout.Row=r;h.Layout.Column=c;
end
function h=button(p,t,cb,color)
h=uibutton(p,'Text',t,'ButtonPushedFcn',cb,'BackgroundColor',color,'FontSize',13,'FontWeight','bold','FontColor',[1 1 1]);
end
function g=layout(parent,cols,rows)
g=uigridlayout(parent,[numel(rows) numel(cols)],'ColumnWidth',cols,'RowHeight',rows,'Padding',[14 10 14 10],...
    'RowSpacing',5,'ColumnSpacing',12,'BackgroundColor',[1 1 1]);
end
function a=linesOf(s)
a=regexp(char(s),'\r\n|\r|\n','split')';
if isempty(a),a={''};end
end
function s=textOf(h)
v=h.Value;
if ischar(v),s=v;return;end
if isstring(v),v=cellstr(v);end
s=strjoin(v(:),newline);
end
function s=pretty(v)
if exist('OCTAVE_VERSION','builtin'),s=jsonencode(v);else,s=jsonencode(v,'PrettyPrint',true);end
end
function s=onOff(test)
if test,s='on';else,s='off';end
end
function s=defaultGrid(v)
if v==0,s='[0,0.1,0.2]';else,s=jsonencode(sort(v*[.9 1 1.1]));end
end
