function folder=EDL_Start_v11(mode)
%% Engineering Decision Lab 1.3 | EE703 | Hamed Mohammed Alanazi
%% Press Run to launch. Use EDL_Start_v11('test') to test graphics before launch.
%% For numerical checks without graphics use EDL_Start_v11(false); RunTests(false)
%% Plain UTF-8 sources are embedded below. Existing installations are retained.
if nargin==0,mode=true;end
testing=isequal(mode,'test')||isequal(mode,"test");
assert(testing||(islogical(mode)&&isscalar(mode)),'Use true, false or ''test''.');
here=fileparts(mfilename('fullpath'));
%% Use the EDL folder next to this launcher. Never install a second project copy.
folder=fullfile(here,'EDL');
stamp=fullfile(folder,'.edl-installed');
if ~isfile(stamp)
    assert(~isfolder(folder)&&~isfile(folder),'Destination already exists. Choose another writable folder.');
    source=readLocal([mfilename('fullpath') '.m']);
    source=strrep(source,sprintf('\r\n'),newline);
    [beg,stop,entries]=regexp(source,'(?m)^%%@EDL:([A-Za-z0-9_+./]+)\n','start','end','tokens');
    assert(numel(beg)==66+1&&strcmp(entries{end}{1},'DONE'),'Incomplete source file.');
    staging=tempname(here);
    [ok,msg]=mkdir(staging);assert(ok&&isempty(msg),'Cannot prepare installation. %s',msg);
    guard=onCleanup(@()discardStaging(staging));
    for j=1:numel(beg)-1
        name=entries{j}{1};
        assert(~isempty(regexp(name,'^((models|\+edl)/)?[A-Za-z0-9_]+\.(m|md|json|html|txt)$','once')),'Unexpected source path.');
        dest=fullfile(staging,name);
        if ~isfolder(fileparts(dest)),mkdir(fileparts(dest));end
        assert(~isfile(dest),'Duplicate source path.');
        block=source(stop(j)+1:beg(j+1)-1);
        writeLocal(dest,block);
        assert(strcmp(readLocal(dest),block),'Read-back failed for %s',name);
    end
    writeLocal(fullfile(staging,'.edl-installed'),'Engineering Decision Lab 1.3');
    assert(~isfolder(folder)&&~isfile(folder),'Destination changed while installing.');
    [ok,msg]=movefile(staging,folder);assert(ok,'Installation failed. %s',msg);
    clear guard
end
assert(strcmp(readLocal(stamp),'Engineering Decision Lab 1.3'),'Version mismatch. Use the complete 1.3 package, or start the new launcher alone in an empty folder.');
addpath(folder,'-begin');rehash;
assert(strcmp(which('EngineeringDecisionLab'),fullfile(folder,'EngineeringDecisionLab.m'))&&...
    strcmp(which('RunTests'),fullfile(folder,'RunTests.m'))&&...
    strcmp(which('edl.app'),fullfile(folder,'+edl','app.m')),...
    'Another EDL copy is active. Select the folder containing the new installer and run it again.');
fprintf('Engineering Decision Lab 1.3   %s\n',folder);
if testing
    RunTests(true);
    EngineeringDecisionLab();
elseif mode
    EngineeringDecisionLab();
end
end

function s=readLocal(file)
fid=fopen(file,'rb');assert(fid>=0,'Cannot read %s',file);
guard=onCleanup(@()fclose(fid));
s=native2unicode(fread(fid,Inf,'*uint8')','UTF-8');
end

function writeLocal(file,s)
fid=fopen(file,'wb');assert(fid>=0,'Choose a writable folder.');
guard=onCleanup(@()fclose(fid));
b=unicode2native(s,'UTF-8');
assert(fwrite(fid,b,'uint8')==numel(b),'Failed to extract %s',file);
end

function discardStaging(folder)
if isfolder(folder),rmdir(folder,'s');end
end
%{
%%@EDL:+edl/app.m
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
%%@EDL:+edl/chartOptions.m
function [modes,preferred]=chartOptions(o,action)
%% Only expose plots for which the completed run actually contains data.
if nargin<2,action=o.action;end
switch o.action
    case 'compare'
        modes={'Means'};
        if numel(o.rows)>1,modes={'Difference','Means'};end
    case 'noise'
        modes={'Noise'};
    case 'sweep'
        modes={'Sensitivity'};
    otherwise
        r=o.result;
        if r.run.n>1,modes={'Convergence','Distribution'};else,modes={'Value'};end
        if ~isempty(r.run.trace),modes{end+1}='Trace';end
        if isfield(o.search,'history')&&~isempty(o.search.history)
            modes=[modes {'Alternatives','Search'}];
        end
end
preferred=modes{1};
if strcmp(action,'trace')&&any(strcmp(modes,'Trace'))
    preferred='Trace';
elseif strcmp(action,'optimize')&&any(strcmp(modes,'Alternatives'))&&...
        (~isempty(o.model.events)||o.result.run.n==1||strcmp(o.model.horizon,'steady'))
    preferred='Alternatives';
end
if isfield(o,'corners')&&o.corners.regionBounded&&~isempty(o.corners.vertices)
    preferred='Feasible region';modes=[{preferred} modes];
    other=o.corners.alternate;
    if ~isempty(other)&&other.regionBounded&&~isempty(other.vertices)
        modes{end+1}='Revised region';
    end
end
end
%%@EDL:+edl/checkX.m
function x=checkX(m,x)
%% Validate a complete scenario before simulating it.
fn=fieldnames(m.variables);
assert(isstruct(x)&&isscalar(x)&&isequal(sort(fn),sort(fieldnames(x))),'Provide exactly the declared decisions.');
for j=1:numel(fn)
    k=fn{j}; b=m.variables.(k);v=x.(k);
    assert(isnumeric(v)&&isscalar(v)&&isfinite(v)&&isreal(v)&&double(v)>=b{1}&&double(v)<=b{2}&&...
        (~strcmp(b{3},'int')||v==fix(v)),['Outside decision bounds or type: ' k]);
    x.(k)=double(v);
end
end
%%@EDL:+edl/compare.m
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
%%@EDL:+edl/cornerStudy.m
function r=cornerStudy(names,coef,sense,A,ops,b,lb,ub,plan,altB)
%% Continuous two-variable LP. All calculations are local and in memory.
%% The alternate right-hand side replaces b only. Inf means an open upper range.
if nargin<10,altB=[];end
if nargin<9,plan=[];end
if isstring(names),names=cellstr(names);end
if ischar(ops)||isstring(ops),ops=cellstr(ops);end
if isstring(sense)&&isscalar(sense),sense=char(sense);end
if isempty(A)&&isnumeric(A),A=zeros(0,2);end
%% MATLAB jsondecode maps null elements of a numeric upper bound array to NaN.
if isnumeric(ub)&&isreal(ub),ub(isnan(ub))=Inf;end
n=size(A,1);
if ~iscellstr(names)||numel(names)~=2||any(cellfun(@(t)isempty(strtrim(t)),names))||strcmp(names{1},names{2})||...
        ~ischar(sense)||~any(strcmp(sense,{'max','min'}))||~iscellstr(ops)||numel(ops)~=n
    error('EDL:Corner','اختر اسمين مختلفين واتجاه التحسين وعلاقة لكل قيد.');
end
ops=strtrim(ops(:));
ops(strcmp(ops,'='))={'=='};ops(strcmp(ops,'≤'))={'<='};ops(strcmp(ops,'≥'))={'>='};
if ~ismatrix(A)||size(A,2)~=2||~valid(A,2*n,false)||~valid(coef,2,false)||...
        ~valid(b,n,false)||~valid(lb,2,true)||~valid(ub,2,true)||any(lb(:)==Inf)||any(ub(:)==-Inf)||...
        (~isempty(plan)&&~valid(plan,2,false))||(~isempty(altB)&&~valid(altB,n,false))||...
        ~all(ismember(ops,{'<=','>=','=='}))
    error('EDL:Corner','راجع معاملات المتغيرين والحدود. يقبل كل قيد علاقة <= أو >= أو ==.');
end
coef=double(coef(:).');lb=double(lb(:));ub=double(ub(:));A=double(A);
b=double(b(:));plan=double(plan(:).');altB=double(altB(:));
r=solveOne(names,coef,sense,A,ops,b,lb,ub,plan);
r.alternate=[];r.delta=NaN;
if ~isempty(altB)
    s=solveOne(names,coef,sense,A,ops,altB,lb,ub,plan);
    r.alternate=s;
    r.lines=[r.lines;{'';'الحالة البديلة مع ثبات بقية المعاملات'}];
    for i=find(altB~=b).'
        r.lines{end+1,1}=sprintf('تغيّر الطرف الأيمن للقيد %d من %.12g إلى %.12g.',i,b(i),altB(i));
    end
    r.lines=[r.lines;s.lines];
    if r.feasible&&r.bounded&&s.feasible&&s.bounded
        r.delta=s.bestScore-r.bestScore;
        r.lines{end+1,1}=sprintf('تغيّر القيمة المثلى = %.12g - (%.12g) = %+.12g',s.bestScore,r.bestScore,r.delta);
    else
        r.lines{end+1,1}='لا يمكن حساب فرق محدود بين القيمتين المثليين.';
    end
end
end

function ok=valid(x,k,allowInf)
ok=isnumeric(x)&&isreal(x)&&numel(x)==k&&~any(isnan(x(:)))&&(allowInf||all(isfinite(x(:))));
end

function r=solveOne(names,c,sense,A,ops,b,lb,ub,plan)
%% Put y=0 and x=0 first for nonnegative variables. Keep only actual bounds.
signObj=1;direction='تعظيم';
if strcmp(sense,'min'),signObj=-1;direction='تصغير';end
lines={sprintf('المتغيران المستمران (%s, %s)',names{:});sprintf('%s  Z = %s',direction,form(c,names))};
for i=1:2
    if isfinite(lb(i)),lines{end+1,1}=sprintf('%s >= %.12g',names{i},lb(i));end
    if isfinite(ub(i)),lines{end+1,1}=sprintf('%s <= %.12g',names{i},ub(i));end
end
for i=1:numel(b)
    lines{end+1,1}=sprintf('القيد %d    %s %s %.12g',i,form(A(i,:),names),ops{i},b(i));
end
B=[0 1;1 0];
G=[-B;B];h=[-flipud(lb);flipud(ub)];keep=isfinite(h);
s=ones(size(b));s(strcmp(ops,'>='))=-1;eq=strcmp(ops,'==');
G=[G(keep,:);A.*s;-A(eq,:)];h=[h(keep);b.*s;-b(eq)];
%% Normalize each row. A negative right side with a zero row is impossible.
scale=max(abs(G),[],2);use=scale>0;
impossible=any(h(~use)<0)||any(lb>ub);
G=G(use,:)./scale(use);h=h(use)./scale(use);
if any(~isfinite(h)),error('EDL:Corner','أعد تحجيم وحدات القيود لتجنب تجاوز دقة الأعداد.');end
V=zeros(0,2);pairs=zeros(0,2);k=size(G,1);
if ~impossible
    for i=1:k-1
        for j=i+1:k
            D=G([i j],:);
            if rcond(D)<64*eps,continue;end
            v=(D\h([i j])).'+0;
            if ~inside(G,h,v),continue;end
            if isempty(V)||~any(all(abs(V-v)<=128*eps(max(abs(V),abs(v))),2))
                V(end+1,:)=v;pairs(end+1,:)=[i j];
            end
        end
    end
end
%% A strip, a half-plane, a line or the whole plane can have no vertices.
%% Their finite optima occur on a boundary or at any point for constant cost.
P=V;
if isempty(P)&&~impossible
    W=[0 0;G.*(h./sum(G.^2,2))];
    for i=1:size(W,1)
        if inside(G,h,W(i,:)),P(end+1,:)=W(i,:);end
    end
end
r.feasible=~isempty(P);r.vertices=V;r.scores=V*c.';r.bestPoint=[];r.bestScore=NaN;
r.bounded=false;r.regionBounded=false;r.planFeasible=[];r.planScore=[];r.rhs=b;
if ~r.feasible
    lines{end+1,1}='لا توجد نقطة تحقق جميع القيود والحدود معًا.';
else
    %% Test recession directions independently of the vertices.
    %% Any nontrivial pointed cone has an extreme ray tangent to a boundary.
    T=[-G(:,2) G(:,1)];rays=[T;-T;eye(2);-eye(2)];
    improving=false;r.regionBounded=true;
    for i=1:size(rays,1)
        d=rays(i,:);
        if inside(G,zeros(k,1),d)
            r.regionBounded=false;
            if signObj*(c*d.')>64*eps(abs(c)*abs(d.')),improving=true;end
        end
    end
    r.bounded=~improving;
    lines{end+1,1}=sprintf('عدد الرؤوس الممكنة بعد فحص جميع القيود = %d',size(V,1));
    for i=1:size(V,1)
        a=pairs(i,1);z=pairs(i,2);
        lines{end+1,1}=sprintf('%s  و  %s',boundary(G(a,:),h(a),names),boundary(G(z,:),h(z),names));
        lines{end+1,1}=pointText(V(i,:),c,r.scores(i));
    end
    if improving
        r.bestScore=signObj*Inf;
        lines{end+1,1}='يمكن تحسين الهدف بلا حد. لا توجد قيمة مثلى منتهية.';
    else
        score=P*c.';[~,idx]=max(signObj*score);
        r.bestPoint=P(idx,:);r.bestScore=score(idx);
        lines{end+1,1}=sprintf('حل أمثل    %s = %.12g    %s = %.12g    Z = %.12g',names{1},P(idx,1),names{2},P(idx,2),score(idx));
        if ~r.regionBounded,lines{end+1,1}='المنطقة الممكنة غير محدودة والقيمة المثلى منتهية.';end
        lines=[lines;checks(P(idx,:),A,ops,b,lb,ub,names)];
    end
end
if ~isempty(plan)
    r.planScore=plan*c.';r.planFeasible=~impossible&&inside(G,h,plan);
    lines{end+1,1}=['الخطة المقترحة    ' pointText(plan,c,r.planScore)];
    lines=[lines;checks(plan,A,ops,b,lb,ub,names)];
    if ~r.planFeasible
        lines{end+1,1}='الخطة غير ممكنة. قيمة الهدف المحسوبة لها لا تدخل في اختيار الحل الأمثل.';
    elseif r.bounded&&abs(r.planScore-r.bestScore)<=128*eps(max(abs([r.planScore r.bestScore])))
        lines{end+1,1}='الخطة ممكنة ومثلى.';
    else
        lines{end+1,1}='الخطة ممكنة ويمكن تحسينها.';
    end
end
r.lines=lines;
end

function ok=inside(G,h,v)
ok=all(isfinite(v))&&all(G*v.'-h<=64*eps(abs(G)*abs(v.')+abs(h)));
end

function lines=checks(p,A,ops,b,lb,ub,names)
%% Show original arithmetic and the amount of each violation.
lines=cell(0,1);
for i=1:numel(b)
    t=A(i,:)*p.';gap=t-b(i);
    if strcmp(ops{i},'>='),gap=-gap;elseif strcmp(ops{i},'=='),gap=abs(gap);end
    status='متحقق';
    if gap>64*eps(abs(A(i,:))*abs(p.')+abs(b(i))),status=sprintf('مخالفة بمقدار %.12g',gap);end
    lines{end+1,1}=sprintf('القيد %d    %s = %.12g    المطلوب %s %.12g    %s',i,sub(A(i,:),p),t,ops{i},b(i),status);
end
for i=1:2
    if p(i)<lb(i)||p(i)>ub(i)
        lines{end+1,1}=sprintf('المتغير %s خارج حدوده.',names{i});
    end
end
end

function t=pointText(p,c,value)
t=sprintf('(%.12g, %.12g)    Z = %s = %.12g',p(1),p(2),sub(c,p),value);
end

function t=sub(c,p)
t=sprintf('%.12g*(%.12g) %+.12g*(%.12g)',c(1),p(1),c(2),p(2));
end

function t=boundary(g,h,names)
v=g(find(g,1));t=sprintf('%s = %.12g',form(g/v,names),h/v+0);
end

function t=form(c,names)
t='';
for i=1:2
    if c(i)==0,continue;end
    if c(i)<0,t=[t ' - '];elseif ~isempty(t),t=[t ' + '];end
    if abs(c(i))~=1,t=[t sprintf('%.12g*',abs(c(i)))];end
    t=[t names{i}];
end
if isempty(t),t='0';end
t=strtrim(t);
end
%%@EDL:+edl/cornerTests.m
function cornerTests()
%% Synthetic regression case. No catalog files, workspace variables or UI state.
names={'x','y'};lo=[0 0];hi=[Inf Inf];ops={'<=','<='};
r=edl.cornerStudy(names,[7 5],'max',[1 1;2 1],ops,[14 20],lo,hi,[8 6],[14 22]);
assert(r.feasible&&r.bounded&&r.regionBounded&&iscolumn(r.lines));
assert(isequal(r.vertices,[0 0;10 0;0 14;6 8])&&isequal(r.scores,[0;70;70;82]));
assert(isequal(r.bestPoint,[6 8])&&r.bestScore==82&&~r.planFeasible&&r.planScore==86);
s=r.alternate;
assert(isequal(s.vertices,[0 0;11 0;0 14;8 6])&&isequal(s.scores,[0;77;70;86]));
assert(isequal(s.bestPoint,[8 6])&&s.planFeasible&&s.planScore==86&&s.bestScore==86&&r.delta==4);
u=edl.cornerStudy(names(:),[7;5],'max',[1 1;2 1],ops(:),[14;20],lo(:),[NaN;NaN]);
assert(isequal(r.vertices,u.vertices)&&isequal(r.bestPoint,u.bestPoint));

%% Parallel, redundant and equality boundaries. The intersection is fractional.
r=edl.cornerStudy(names,[2;1],'min',[1 1;1 0;2 2],{'=','>=','=='},[3;0.5;6],lo,hi);
assert(size(r.vertices,1)==2&&r.bestScore==3.5&&isequal(r.bestPoint,[0.5 2.5]));
r=edl.cornerStudy(names,[1 1],'max',[1 1;2 2],ops,[3;6],lo,hi,[1 2]);
assert(size(r.vertices,1)==3&&r.bestScore==3&&r.planFeasible);
r=edl.cornerStudy(names,[1 -1],'max',[],{},[],[1 2],[4 5],[4 1]);
assert(size(r.vertices,1)==4&&r.bestScore==2&&~r.planFeasible);

%% Infeasibility, one-point region, zero rows and an unbounded improving ray.
r=edl.cornerStudy(names,[1 2],'max',[1 1],{'<='},-1,lo,hi,[0 0],0);
assert(~r.feasible&&~r.planFeasible&&isnan(r.delta)&&r.alternate.feasible);
assert(size(r.alternate.vertices,1)==1&&r.alternate.bestScore==0);
r=edl.cornerStudy(names,[1 1],'max',[0 0],{'>='},1,lo,hi,[],0);
assert(~r.feasible&&r.alternate.feasible&&~r.alternate.bounded&&r.alternate.bestScore==Inf);
r=edl.cornerStudy(names,[1 2],'min',[1 1],{'>='},1,lo,hi);
assert(r.feasible&&r.bounded&&~r.regionBounded&&r.bestScore==1);
%% Lineality can give a finite optimum with no vertices.
r=edl.cornerStudy(names,[1 0],'max',[1 0],{'<='},4,-hi,hi);
assert(r.feasible&&isempty(r.vertices)&&~r.regionBounded&&r.bounded&&r.bestScore==4);
r=edl.cornerStudy(names,[0 1],'min',[],{},[],-hi,hi);
assert(r.feasible&&~r.bounded&&r.bestScore==-Inf);
bad=false;
try
    edl.cornerStudy(names,[1 2],'max',[1 1],{'<'},1,lo,hi);
catch ex
    bad=strcmp(ex.identifier,'EDL:Corner');
end
assert(bad,'Invalid comparison accepted.');
fprintf('PASS: continuous two-variable LP vertices, plans, alternatives, infeasibility and unboundedness.\n');
end
%%@EDL:+edl/courseStudy.m
function [w,api]=courseStudy(onAccept,show)
%% EE703 | بناء دراسة مستقلة من معطيات الطالب، دون تحميل حالة جاهزة.
if nargin<2,show=true;end
if nargin<1 || isempty(onAccept),onAccept=@openLab;end
ink=[.07 .18 .26];teal=[.015 .43 .39];pale=[.94 .97 .975];white=[1 1 1];
w=uifigure('Name','EE703   |   إنشاء دراسة جديدة','Visible','off',...
    'Position',[52 42 1040 714],'AutoResizeChildren','off','Scrollable','on','Color',pale);
canvas=uipanel(w,'BorderType','none','BackgroundColor',pale);
resize([],[]);w.SizeChangedFcn=@resize;
root=gridOf(canvas,{'1x'},{56,'1x',38,42});root.BackgroundColor=pale;
header=gridOf(root,{210,'1x'},{'1x'});header.BackgroundColor=ink;
badge=caption(header,'EE703   /   STUDY',16);badge.FontColor=[.51 .88 .8];badge.HorizontalAlignment='left';
heading=caption(header,'مسألة جديدة من الصفر',20);heading.FontColor=white;
tabs=uitabgroup(root);pages=cell(1,5);
titles={'١   تعريف المسألة','٢   القرارات والثوابت','٣   المحاكاة','٤   الهدف والقيود','٥   التحقق والمراجعة'};
for k=1:numel(pages),pages{k}=uitab(tabs,'Title',titles{k},'BackgroundColor',white);end
status=caption(root,'اكتب عنوان المسألة واختر نوع النموذج. يمكنك الرجوع إلى أي خطوة دون فقد المدخلات.',13);
nav=gridOf(root,{192,145,'1x',118,118},{'1x'});nav.Padding=[0 0 0 0];nav.BackgroundColor=pale;
transfer=action(nav,'فتح الدراسة في المختبر',@accept,teal);
action(nav,'فحص الصياغة',@preview,ink);
caption(nav,'',12);
action(nav,'السابق',@(~,~)move(-1),ink);
action(nav,'التالي',@(~,~)move(1),teal);
h=struct();
%% ١. تحديد النظام والأساس الفيزيائي قبل كتابة الدالة الرياضية.
a=gridOf(pages{1},{'1x','1x'},{26,36,24,'1x',24,'1x',24,'1x'});
caption(a,'نوع النموذج',14);caption(a,'عنوان الدراسة',14);
h.kind=uidropdown(a,'Items',{'معادلات مباشرة وأمثلية حتمية','مونت كارلو وأمثلية عشوائية',...
    'سلسلة ماركوف متقطعة الزمن  DTMC','محاكاة أحداث  DES / CTMC / GSMP'},...
    'ItemsData',{'direct','mc','dtmc','events'},'Value','direct','ValueChangedFcn',@switchMode);
h.title=lineInput(a,'');
area(a,3,[1 2],'ما السؤال الهندسي؟ حدّد ما يدخل النظام وما يقع خارج حدوده.','description');
area(a,5,1,'الافتراضات وحدود التطبيق','assumptions');
area(a,5,2,'القانون الحاكم أو علاقة المدخلات بالمخرجات','laws');
area(a,7,1,'خطة التحقق أو نتيجة يدوية للمقارنة','validation');
area(a,7,2,'وحدات المدخلات والمخرجات والزمن','units');
%% ٢. تُترك الجداول الاختيارية فارغة للتقييم دون متغيرات قرار.
a=gridOf(pages{2},{'1x'},{30,'1x','1x'});
caption(a,'استخدم رموزًا إنجليزية فريدة تبدأ بحرف. اترك الصف فارغًا إذا لم تحتاجه. تعني int عددًا صحيحًا و real عددًا حقيقيًا.',13);
h.variables=sheet(a,'متغيرات القرار  •  أدخل نقطة البدء داخل الحدود',...
    {'الرمز','الحد الأدنى','الحد الأعلى','النوع','قيمة البدء'},{'','','','real',''},4,{'real','int'});
h.constants=sheet(a,'الثوابت  •  معاملات النموذج المعروفة',{'الرمز','القيمة'},{'',''});
%% ٣. لا تنتقل بيانات الأوضاع غير المحددة إلى النموذج النهائي.
a=gridOf(pages{3},{'1x'},{30,64,'1x'});
modeDescription=caption(a,'',14);
settings=gridOf(a,{'1x','1x','1x','1x'},{23,31});settings.Padding=[0 0 0 0];
caption(settings,'تكرارات التحقق',13);caption(settings,'البذرة العشوائية',13);
caption(settings,'مستوى الثقة',13);caption(settings,'نصف عرض الفاصل المستهدف',13);
h.runs=lineInput(settings,'2000');h.seed=lineInput(settings,'703');
h.confidence=lineInput(settings,'0.95');h.precision=lineInput(settings,'0.005');
modes={'direct','mc','dtmc','events'};blocks=cell(1,4);
for k=1:4
    blocks{k}=at(uipanel(a,'BorderType','none','BackgroundColor',white,'Visible','off'),3,1);
end
g=gridOf(blocks{1},{'1x'},{42,32,32,32});
caption(g,'المعادلات المباشرة لا تحتاج إلى تكرارات محاكاة.',17);
caption(g,'انتقل إلى الهدف والقيود واكتب مقياسًا واحدًا على الأقل بدلالة القرارات والثوابت.',14);
caption(g,'للتقييم الثابت سيستخدم المختبر قيم البدء. للبحث عن حل أمثل أضف متغير قرار واحدًا على الأقل.',14);
caption(g,'لتضمين عدم اليقين أو الزمن غيّر نوع النموذج في خطوة تعريف المسألة.',14);
g=gridOf(blocks{2},{'1x'},{'1x',26,26});
h.random=sheet(g,'المدخلات العشوائية المستقلة في كل تكرار',...
    {'الرمز','التوزيع','المعامل الأول','المعامل الثاني'},{'','normal','',''},2,{'normal','uniform','exp','weibull'});
caption(g,'normal  المتوسط والانحراف المعياري     •     uniform  الحد الأدنى والحد الأعلى',13);
caption(g,'exp  المتوسط فقط واترك الثاني فارغًا     •     weibull  الشكل ثم المقياس',13);
g=gridOf(blocks{3},{'1x','1x'},{23,30,25,'1x',25});
caption(g,'رقم الحالة الابتدائية، يبدأ الترقيم من صفر',13);caption(g,'عدد الانتقالات',13);
h.initial=lineInput(g,'');h.steps=lineInput(g,'');
area(g,3,[1 2],'مصفوفة الانتقال  P  •  صف في كل سطر. افصل الاحتمالات بمسافة أو بالرمز | عند وجود مسافات داخل التعبير.','matrix');
at(caption(g,'تُجمع احتمالات كل صف إلى 1. استخدم الرمز state في مقياس الحالة النهائية بعد آخر انتقال.',13),5,[1 2]);
g=gridOf(blocks{4},{'1x'},{32,'1x','1x',24});
timing=gridOf(g,{110,'1x',110,'1x'},{'1x'});timing.Padding=[0 0 0 0];
caption(timing,'مدة القياس',13);h.duration=lineInput(timing,'');
caption(timing,'زمن الإحماء',13);h.warmup=lineInput(timing,'0');
h.states=sheet(g,'الحالات  •  الحد الأدنى صفر',{'الرمز','قيمة البداية','الحد الأعلى'},{'','',''});
h.events=sheet(g,'الأحداث  •  اكتب تحديثات متزامنة مثل  q=q+1  وافصل بينها بالرمز |',...
    {'الاسم','الساعة','شرط التفعيل','القيمة','الشكل','التحديثات'},{'','rate','','','',''},2,{'rate','fixed','weibull'});
caption(g,'rate  معدل أسي   •   fixed  تأخير ثابت   •   weibull  مقياس وشكل   •   شرط التفعيل الفارغ يعني التفعيل الدائم.',13);
%% ٤. تُحسب المقاييس أولًا ثم يُقيّم الهدف والقيود على المتوسطات.
a=gridOf(pages{4},{'1x'},{25,'1x',25,34,'1x',25});
caption(a,'اكتب التعبير فقط في عمود المعادلة. استخدم * للضرب و ^ للأس. يمكن إدخال قيمة مرجعية مستقلة لكل مقياس.',13);
h.metrics=sheet(a,'المقاييس  •  عرّف كل مقياس بدلالة المدخلات والحالة مباشرة',...
    {'رمز المقياس','المعادلة','مرجع عددي اختياري'},{'','',''});
caption(a,'الهدف  •  اكتب اسم مقياس أو تعبيرًا بدلالة متوسطات المقاييس والقرارات والثوابت. إذا تركته فارغًا يُستخدم أول مقياس.',13);
obj=gridOf(a,{154,'1x',152},{'1x'});obj.Padding=[0 0 0 0];
h.sense=uidropdown(obj,'Items',{'تصغير  min','تعظيم  max'},'ItemsData',{'min','max'},'Value','min');
h.objective=lineInput(obj,'');
h.method=uidropdown(obj,'Items',{'بحث تلقائي','حصر كامل','خطي','تطور تفاضلي','هجين'},...
    'ItemsData',{'auto','enumerate','linear','de','hybrid'},'Value','auto');
h.constraints=sheet(a,'القيود الاختيارية  •  علاقة واحدة في كل صف',...
    {'الطرف الأيسر','العلاقة','الطرف الأيمن'},{'','<=',''},2,{'<=','>=','=='});
caption(a,'القيود هنا على القيم المتوقعة. تتوفر القيود الاحتمالية وإعدادات البحث التفصيلية في المختبر.',13);
%% ٥. المعاينة تُبنى مجددًا عند كل طلب من المدخلات الحالية.
a=gridOf(pages{5},{'1x'},{27,'1x',26,76});
caption(a,'راجع الصياغة وتحقق من اتساق الوحدات. ينفّذ المختبر التقييم أو البحث بعد فتح الدراسة.',14);
review=uitextarea(a,'Editable','off','FontSize',14,'Value',{'اضغط فحص الصياغة لعرض المعادلات والحدود.'});
area(a,3,1,'ملاحظات الباحث  •  كيف ستفحص الحل وتفسر حدود النتيجة؟','notes');
tabs.SelectedTab=pages{1};switchMode([],[]);
for keyName=fieldnames(h)'
    field=h.(keyName{1});
    if strcmp(keyName{1},'kind'),continue;end
    if isprop(field,'CellEditCallback'),field.CellEditCallback=@invalidate;
    elseif isprop(field,'ValueChangedFcn'),field.ValueChangedFcn=@invalidate;end
end
api=struct('fields',h,'tabs',tabs,'collect',@collect,'preview',@preview,'accept',@accept,...
    'review',review,'status',status,'transfer',transfer,'switchMode',@switchMode);
api.pages=pages;w.UserData=api;
if show,w.Visible='on';end

    function resize(~,~)
        d=w.Position;canvas.Position=[1 1 max(975,d(3)-2) max(670,d(4)-2)];
    end
    function area(parent,r,c,label,key)
        at(caption(parent,label,13),r,c);
        h.(key)=at(uitextarea(parent,'Value',{''},'FontSize',14),r+1,c);
    end
    function switchMode(source,~)
        ix=find(strcmp(modes,h.kind.Value),1);
        for j=1:4,blocks{j}.Visible='off';end
        blocks{ix}.Visible='on';settings.Visible='on';
        if ix==1,settings.Visible='off';end
        modeDescription.Text=h.kind.Items{ix};
        if ~isempty(source),invalidate();end
    end
    function invalidate(varargin)
        status.Text='تغيّرت المدخلات. اضغط فحص الصياغة لمراجعة الدراسة الحالية.';
        review.Value={status.Text};
    end
    function move(step)
        j=find(cellfun(@(p)isequal(p,tabs.SelectedTab),pages),1);
        dest=max(1,min(5,j+step));
        if dest==5,preview();else,tabs.SelectedTab=pages{dest};end
    end
    function m=collect()
        m=struct('title',strtrim(h.title.Value));
        require(~isempty(m.title),'أدخل عنوان الدراسة في الخطوة الأولى.');
        for key={'description','laws','units','assumptions','validation','notes'}
            m.(key{1})=strjoin(linesOf(h.(key{1})),newline);
        end
        m.baseline=struct();m.variables=struct();m.constants=struct();m.metrics=struct();m.references=struct();
        v=readRows(h.variables,4);
        for j=1:size(v,1)
            name=uniqueName(v{j,1},m.variables);
            lo=number(v{j,2},name);hi=number(v{j,3},name);x=number(v{j,5},name);
            require(lo<=x && x<=hi,['راجع الحدود وقيمة البدء للمتغير ' name]);
            require(~strcmp(v{j,4},'int') || all(fix([lo hi x])==[lo hi x]),['أدخل حدودًا وقيمة بدء صحيحة للمتغير ' name]);
            m.variables.(name)={lo,hi,v{j,4}};m.baseline.(name)=x;
        end
        v=readRows(h.constants,[]);
        for j=1:size(v,1)
            name=uniqueName(v{j,1},m.constants);m.constants.(name)=number(v{j,2},name);
        end
        if ~strcmp(h.kind.Value,'direct')
            m.runs=number(h.runs.Value,'التكرارات');m.seed=number(h.seed.Value,'البذرة');
            m.confidence=number(h.confidence.Value,'الثقة');m.precision=number(h.precision.Value,'نصف العرض');
            require(m.runs>=30 && m.runs<=1e6 && m.runs==fix(m.runs),'أدخل عدد تكرارات صحيحًا من 30 إلى مليون.');
        end
        switch h.kind.Value
            case 'mc'
                v=readRows(h.random,2);m.random=struct();
                require(~isempty(v),'أضف مدخلًا عشوائيًا واحدًا على الأقل لمونت كارلو.');
                for j=1:size(v,1)
                    name=uniqueName(v{j,1},m.random);
                    if strcmp(v{j,2},'exp') && isempty(v{j,4}),v{j,4}='0';end
                    m.random.(name)={v{j,2},number(v{j,3},name),number(v{j,4},name)};
                end
            case 'dtmc'
                m.initial=number(h.initial.Value,'الحالة الابتدائية');m.steps=number(h.steps.Value,'عدد الانتقالات');
                m.matrix=transitionRows(linesOf(h.matrix));
            case 'events'
                m.duration=number(h.duration.Value,'مدة القياس');m.warmup=number(h.warmup.Value,'زمن الإحماء');
                v=readRows(h.states,[]);m.states=struct();
                require(~isempty(v),'أدخل حالة واحدة على الأقل.');
                for j=1:size(v,1)
                    name=uniqueName(v{j,1},m.states);
                    m.states.(name)=[number(v{j,2},name) number(v{j,3},name)];
                end
                m.events=buildEvents(readRows(h.events,2),m.states);
        end
        v=readRows(h.metrics,[]);
        require(~isempty(v),'أدخل رمز مقياس ومعادلته في الخطوة الرابعة.');
        for j=1:size(v,1)
            name=uniqueName(v{j,1},m.metrics);
            require(~isempty(v{j,2}),['اكتب معادلة المقياس ' name]);
            m.metrics.(name)=v{j,2};
            if ~isempty(v{j,3}),m.references.(name)=number(v{j,3},name);end
        end
        m.objective=strtrim(h.objective.Value);m.sense=h.sense.Value;
        m.search=struct('method',h.method.Value);
        v=readRows(h.constraints,2);m.constraints=cell(1,size(v,1));
        for j=1:size(v,1)
            require(~isempty(v{j,1})&&~isempty(v{j,3}),'أكمل طرفي كل قيد.');
            m.constraints{j}=[v{j,1} ' ' v{j,2} ' ' v{j,3}];
        end
        m=edl.model(m);
        if strcmp(h.kind.Value,'dtmc') || strcmp(h.kind.Value,'direct'),edl.exact(m,m.baseline);end
    end
    function m=preview(varargin)
        m=[];
        try
            m=collect();review.Value=edl.formulation(m);tabs.SelectedTab=pages{5};
            status.Text='اجتازت الصياغة الفحص البنيوي. راجع المعادلات ثم افتح الدراسة لاختبار الأداء والقيود.';
        catch ex,problem(ex);end
    end
    function m=accept(varargin)
        m=[];
        try
            m=collect();onAccept(m);delete(w);
        catch ex,problem(ex);end
    end
    function problem(ex)
        status.Text=ex.message;review.Value={ex.message};
        if show,uialert(w,ex.message,'راجع مدخلات المسألة');else,rethrow(ex);end
    end
    function openLab(m)
        [~,u]=edl.app(show);u.load(m);
    end
    function t=sheet(parent,txt,headers,blank,choice,items)
        pane=gridOf(parent,{'1x',94,104},{30,'1x'});pane.Padding=[0 0 0 0];
        caption(pane,txt,13);
        formats=repmat({'char'},1,numel(headers));
        if nargin>4,formats{choice}=items;end
        widths=num2cell(repmat(floor(820/numel(headers)),1,numel(headers)));
        if numel(headers)==6,widths={122,100,160,130,85,223};
        elseif numel(headers)==3&&nargin>4,widths={360,100,360};
        elseif numel(headers)==3&&strcmp(headers{2},'المعادلة'),widths={165,475,180};end
        t=at(uitable(pane,'Data',blank,'ColumnName',headers,'ColumnEditable',true(1,numel(headers)),...
            'ColumnFormat',formats,'ColumnWidth',widths),2,[1 3]);
        at(action(pane,'إضافة صف',@(~,~)changeRows(t,blank,true),teal),1,2);
        at(action(pane,'حذف الأخير',@(~,~)changeRows(t,blank,false),ink),1,3);
    end
    function changeRows(t,blank,add)
        v=t.Data;
        if add,t.Data=[v;blank];
        elseif size(v,1)<=1,t.Data=blank;
        else,t.Data=v(1:end-1,:);end
        invalidate();
    end
    function t=caption(parent,txt,sz)
        t=uilabel(parent,'Text',txt,'FontColor',ink,'FontSize',sz,'FontWeight','bold',...
            'Interpreter','none','HorizontalAlignment','right');
    end
end

function g=gridOf(p,c,r)
g=uigridlayout(p,[numel(r) numel(c)],'ColumnWidth',c,'RowHeight',r,'BackgroundColor',[1 1 1],...
    'Padding',[12 9 12 9],'ColumnSpacing',9,'RowSpacing',6);
end
function h=action(p,t,cb,color)
h=uibutton(p,'Text',t,'ButtonPushedFcn',cb,'BackgroundColor',color,'FontColor',[1 1 1],...
    'FontSize',13,'FontWeight','bold');
end
function h=lineInput(p,val)
h=uieditfield(p,'text','Value',val,'FontSize',14);
end
function h=at(h,row,col)
h.Layout.Row=row;h.Layout.Column=col;
end
function lines=linesOf(h)
lines=h.Value;
if ischar(lines),lines=regexp(lines,'\r\n|\r|\n','split');elseif isstring(lines),lines=cellstr(lines);end
lines=lines(:);
end
function v=readRows(t,skip)
v=t.Data;
for i=1:numel(v)
    if isempty(v{i}),v{i}='';
    elseif isnumeric(v{i}),v{i}=num2str(v{i},17);
    else,v{i}=strtrim(char(v{i}));end
end
cols=1:size(v,2);cols(skip)=[];
v(all(cellfun(@isempty,v(:,cols)),2),:)=[];
end
function s=uniqueName(s,obj)
require(isvarname(s)&&~isempty(regexp(s,'^[A-Za-z][A-Za-z0-9_]*$','once')),...
    ['رمز ناقص أو غير صالح. استخدم حروفًا إنجليزية وابدأ بحرف. ' s]);
require(~isfield(obj,s),['رمز مكرر في الجدول ' s]);
end
function x=number(txt,name)
x=str2double(txt);
require(isscalar(x)&&isreal(x)&&isfinite(x),['أدخل رقمًا حقيقيًا محدودًا في حقل ' name]);
end
function require(ok,msg)
if ~ok,error('EDL:Study','%s',msg);end
end
function p=transitionRows(lines)
lines=strtrim(lines);lines=lines(~cellfun(@isempty,lines));n=numel(lines);
require(n>=1&&n<=256,'أدخل مصفوفة انتقال من حالة واحدة إلى 256 حالة.');
p=cell(n,n);
for i=1:n
    s=lines{i};
    if any(s=='|'),row=strtrim(regexp(s,'\|','split'));else,row=regexp(s,'\s+','split');end
    require(numel(row)==n && all(~cellfun(@isempty,row)),'يجب أن يساوي عدد الاحتمالات في كل صف عدد الحالات.');
    p(i,:)=row;
end
x=cellfun(@str2double,p);
if isreal(x)&&all(isfinite(x(:))),p=x;end
end
function events=buildEvents(rows,states)
require(~isempty(rows),'أدخل حدثًا واحدًا على الأقل.');
events=struct('name',{},'clock',{},'enabled',{},'value',{},'shape',{},'set',{});
for i=1:size(rows,1)
    v=rows(i,:);shape=1;
    require(~isempty(v{1})&&~isempty(v{4}),'أدخل اسم الحدث وقيمة الساعة.');
    if isempty(v{3}),v{3}='1';end
    if strcmp(v{2},'weibull'),shape=number(v{5},v{1});
    else,require(isempty(v{5}),'معامل الشكل خاص بساعة weibull.');end
    updates=struct();parts=regexp(v{6},'\|','split');
    for j=1:numel(parts)
        p=regexp(strtrim(parts{j}),'^([A-Za-z][A-Za-z0-9_]*)\s*=\s*(.+)$','tokens','once');
        require(~isempty(p)&&isfield(states,p{1})&&~isfield(updates,p{1}),...
            ['استخدم تحديثًا واحدًا لكل حالة معرّفة، مثل q=q+1 في الحدث ' v{1}]);
        updates.(p{1})=p{2};
    end
    events(i)=struct('name',v{1},'clock',v{2},'enabled',v{3},'value',v{4},'shape',shape,'set',updates);
end
end
%%@EDL:+edl/courseTests.m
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
%%@EDL:+edl/encode.m
function [s,m]=encode(m)
%% Return JSON and the equivalent object for GUI fields and nested result files.
if isfield(m,'callback')&&isa(m.callback,'function_handle'),m.callback=func2str(m.callback);end
for f={'events','scenarios'}
    k=f{1};
    if isfield(m,k)&&isstruct(m.(k))&&isscalar(m.(k)),m.(k)={m.(k)};end
end
%% JSON encoders can flatten a 2-D cell array in column-major order.
%% Use a vector of rows, including for one-state matrices. Preserve nested rows.
if isfield(m,'matrix') && ~isempty(m.matrix)
    P=m.matrix;
    if isnumeric(P)&&isscalar(P)
        m.matrix={{P}};
    elseif iscell(P) && ~(isvector(P)&&all(cellfun(@(r)iscell(r)||(isnumeric(r)&&~isscalar(r)),P)))
        m.matrix=cell(size(P,1),1);
        for i=1:size(P,1),m.matrix{i}=P(i,:);end
    end
end
if exist('OCTAVE_VERSION','builtin'),s=jsonencode(m);else,s=jsonencode(m,'PrettyPrint',true);end
end
%%@EDL:+edl/evaluate.m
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
%%@EDL:+edl/exact.m
function [window,steady,math] = exact(m,x,rules)
%% Independent expectations for a deterministic formula, a DTMC or a CTMC.
%% For a DTMC the estimand is the terminal reward after m.steps transitions.
%% For a CTMC it is the time average over [warmup,warmup+duration).
%% No analytical claim is made for general clocks or random parameters.
window=struct(); steady=struct(); math=struct();
if isfield(m,'callback') || ~isempty(fieldnames(m.random)), return; end
if nargin<3, x=edl.checkX(m,x); end
env=m.constants; dec=fieldnames(x);
for j=1:numel(dec), env.(dec{j})=x.(dec{j}); end
names=fieldnames(m.metrics);
if ~isempty(m.matrix)
    if ~isempty(m.events), error('EDL:Mixed','Choose events or a transition matrix.'); end
    P=transition(m.matrix,env);
    n=size(P,1);
    validateattributes(m.initial,{'numeric'},{'scalar','integer','nonnegative','<',n});
    validateattributes(m.steps,{'numeric'},{'scalar','integer','>=',1,'<=',100000});
    init=zeros(1,n); init(m.initial+1)=1;
    env.state=(0:n-1)';
    R=rewards(m,env,n,names);
    pend=probabilities(init*(P^m.steps));
    window=asStruct(names,pend*R);
    %% A unique invariant vector need not be the limiting law of a periodic chain.
    stat=invariant(P-eye(n));
    math=struct('P',P,'R',R,'metricNames',{names},'states',env.state,...
        'stateNames',{{'state'}},'pi0',init,'piEnd',pend,'piSteady',stat,...
        'estimand','Terminal reward; invariant vector need not be a limit');
    return
end
if isempty(m.events)
    window=asStruct(names,rewards(m,env,1,names));
    return
end
if ~all(strcmp({m.events.clock},'rate')), return; end
if nargin<3, rules=edl.simRules(m); end
%% Enumerate only states reachable from the given start. Each enabled event
%% uses the same pre-transition values for all simultaneous assignments.
s=fieldnames(m.states);
b=zeros(numel(s),2);
for i=1:numel(s), b(i,:)=reshape(m.states.(s{i}),1,2); end
if any(b(:)~=fix(b(:))) || any(b(:)>flintmax), return; end
cap=128;
states=zeros(cap,numel(s)); states(1,:)=b(:,1)';
Q=zeros(cap); n=1; i=1;
while i<=n
    d=env;
    for k=1:numel(s), d.(s{k})=states(i,k); end
    for j=1:numel(rules)
        r=rules(j);
        if edl.expr(r.enabled,d)<=0, continue; end
        rate=edl.expr(r.value,d);
        if ~isfinite(rate) || rate<0
            error('EDL:Rate','Invalid rate in event %s.',r.name);
        end
        if rate==0, continue; end
        next=states(i,:);
        for a=1:numel(r.targets)
            key=r.targets{a};
            next(strcmp(s,key))=edl.expr(r.set.(key),d);
        end
        if any(~isfinite(next)) || any(next<0) || any(next>b(:,2)')
            error('EDL:State','Event %s leaves declared state bounds.',r.name);
        end
        if any(next~=fix(next)), return; end
        k=find(all(bsxfun(@eq,states(1:n,:),next),2),1);
        if isempty(k)
            if n>=cap, return; end
            n=n+1; states(n,:)=next; k=n;
        end
        if i~=k, Q(i,k)=Q(i,k)+rate; end
    end
    Q(i,i)=-sum(Q(i,:));
    i=i+1;
end
[states,order]=sortrows(states(1:n,:));
Q=Q(order,order);
init=double(order(:)'==1);
for k=1:numel(s), env.(s{k})=states(:,k); end
R=rewards(m,env,n,names);
w=m.warmup; T=m.duration;
%% The upper-right block integrates exp(Q*t) without inverting singular Q.
%% Time is normalized to [0,1]. An identity block yields occupation fractions.
if any(~isfinite(Q(:))) || ~isfinite(norm(Q,inf)*(T+w))
    error('EDL:Rate','Generator/time product overflows. Rescale the model.');
end
if w>0, start=probabilities(init*expm(Q*w)); else, start=init; end
F=expm([Q*T eye(n); zeros(n,2*n)]);
occ=probabilities(start*F(1:n,n+1:2*n));
pend=probabilities(start*F(1:n,1:n));
window=asStruct(names,occ*R);
stat=invariant(Q);
if ~isempty(stat), steady=asStruct(names,stat*R); end
math=struct('Q',Q,'R',R,'metricNames',{names},'stateNames',{s},...
    'states',states,'pi0',init,'piEnd',pend,'piWindow',occ,...
    'piSteady',stat,'estimand','Mean reward over the measurement window');
end

function p=probabilities(p)
%% Reject unstable matrix calculations before removing small roundoff drift.
%% Over long horizons, a drift in total mass can change a threshold decision.
if any(~isfinite(p)) || abs(sum(p)-1)>1e-7 || min(p)<-1e-9
    error('EDL:Condition','Unstable state probabilities. Rescale or shorten the model.');
end
p=max(0,p); p=p/sum(p);
end

function R=rewards(m,env,n,names)
R=zeros(n,numel(names));
for j=1:numel(names)
    v=edl.expr(m.metrics.(names{j}),env);
    if ~isreal(v) || any(~isfinite(v(:))) || ~(isscalar(v)||numel(v)==n)
        error('EDL:Metric','Invalid reward %s.',names{j});
    end
    R(:,j)=v(:);
end
end

function y=asStruct(names,v)
if ~isreal(v) || any(~isfinite(v)), error('EDL:Metric','Invalid analytical mean.'); end
y=struct();
for j=1:numel(names), y.(names{j})=v(j); end
end

function p=invariant(Q)
%% Avoid claiming a unique stationary solution when the equations are singular.
n=size(Q,1); p=[];
if n==1, p=1; return; end
scale=norm(Q,inf); if scale==0, return; end
B=Q'/scale; B(n,:)=1;
if rcond(B)<=1e-13, return; end
v=(B\[zeros(n-1,1);1])';
if all(isfinite(v)) && min(v)>=-1e-10 && norm(v*Q/scale,inf)<1e-9
    v=max(0,v); p=v/sum(v);
end
end

function P=transition(M,env)
if iscell(M)
    if isvector(M) && all(cellfun(@(v) iscell(v) || (isnumeric(v) && ~isscalar(v)), M))
        rows=cell(numel(M),1);
        for j=1:numel(M)
            row=M{j};
            if isnumeric(row), row=num2cell(row); end
            rows{j}=reshape(row,1,[]);
        end
        M=vertcat(rows{:});
    end
    P=zeros(size(M));
    for j=1:numel(M)
        entry=M{j};
        if ~(ischar(entry) || (isstring(entry) && isscalar(entry)) || ...
                (isnumeric(entry) && isreal(entry) && isscalar(entry)))
            error('EDL:Matrix','Use one number or expression per transition probability.');
        end
        P(j)=edl.expr(entry,env);
    end
else
    P=M;
end
if ~isnumeric(P) || ~isreal(P) || ~ismatrix(P) || size(P,1)~=size(P,2) || ...
        size(P,1)>256 || any(~isfinite(P(:))) || any(P(:)<0) || any(abs(sum(P,2)-1)>1e-10)
    error('EDL:Matrix','Use a square transition matrix with 1 to 256 nonnegative rows summing to 1.');
end
P=double(P);
P=bsxfun(@rdivide,P,sum(P,2));
end
%%@EDL:+edl/explainTests.m
function explainTests()
%% No network or keys. Check the study summary and the free-only request contract.
m=edl.model(1);m.notes='PRIVATE_MARKER';m.title=m.notes;
o=edl.solve(m,'optimize');[lines,prompt]=edl.interpret(o);
assert(iscolumn(lines)&&ischar(prompt)&&isrow(prompt)&&numel(prompt)<=4800);
assert(~contains(prompt,m.notes)&&contains(prompt,'81.0797%')&&contains(prompt,'80%'));
assert(contains(prompt,'1.07966')&&contains(prompt,'(k)'));
o.traceSelected=true;[~,p]=edl.interpret(o);assert(contains(p,'مسارًا واحدًا'));
m.horizon='steady';s=edl.solve(m,'optimize');
[~,p]=edl.interpret(s);assert(contains(p,'على الحد')&&contains(p,'الاستقرار'));
m.baseline.k=2;bad=edl.solve(m,'evaluate');
[~,p]=edl.interpret(bad);assert(~bad.feasible&&contains(p,'لم يجتز')&&contains(p,'79.6813%'));
[~,p]=edl.interpret(edl.solve(m,'compare'));assert(contains(p,'المرجعي'));
[~,p]=edl.interpret(edl.sweep(m,'repair',[2 2.1]));assert(contains(p,'1 من 2'));
[~,p]=edl.interpret(edl.noise(14,30,703,20));assert(contains(p,'التحقق'));
%% Simulate complete, empty, truncated, unavailable and rejected replies.
sequence=200;seen={};steps={};cancelAt=0;
[answer,model,n]=edl.freeExplain(prompt,@fixture,@progress);
assert(n==1&&strcmp(answer,'تفسير تجريبي')&&strcmp(model,seen{1})&&numel(seen)==1);
for bad=[-1 -2 -3 -8 -9 -10 -12 -13 -14 404 408 500 502 503 504 0]
    seen={};steps={};sequence=[bad 200];
    [answer,model,n]=edl.freeExplain(prompt,@fixture,@progress);
    assert(n==2&&numel(unique(seen))==2&&strcmp(model,seen{2})&&strcmp(answer,'تفسير تجريبي'));
    assert(numel(steps)==numel(seen));
end
seen={};steps={};sequence=[-3 -2 200];
[answer,model,n]=edl.freeExplain(prompt,@fixture,@progress);
assert(n==3&&numel(unique(seen))==3&&strcmp(model,seen{3})&&strcmp(answer,'تفسير تجريبي'));
%% No retries on account errors, unsafe replies, content filters or nonzero cost.
codes=[401 402 403 429 400 -4 -5 -6 -7 -11];
expected={'Denied','FreeOnly','Denied','Limit','Provider','Cost','Limit','Unsafe','Key','Filtered'};
for j=1:numel(codes)
    sequence=[codes(j) 200];checkFailure(expected{j},1);
end
seen={};steps={};sequence=-15;
[~,~,n]=edl.freeExplain(prompt,@fixture,@progress);assert(n==1);
sequence=[-14 -13 -14];checkFailure('Conflict',3);
sequence=[-3 -1 -2];checkFailure('Reply',3);
sequence=[-2 429 200];checkFailure('Limit',2);
sequence=[-2 200];cancelAt=2;checkFailure('Cancelled',1);
fprintf('PASS: distinct free models, incomplete replies, stop conditions and private text exclusion.\n');
    function checkFailure(tag,count)
        seen={};steps={};failed=false;
        try
            edl.freeExplain(prompt,@fixture,@progress);
        catch ex
            failed=strcmp(ex.identifier,['EDL:' tag])&&~contains(ex.message,'PRIVATE_MARKER');
        end
        assert(failed&&numel(seen)==count,'Unexpected retry count or unsafe response for %s.',tag);
    end
    function active=progress(index,total,id,reason)
        assert(total==3&&index==numel(steps)+1&&isempty(reason)==(index==1));
        steps{end+1}=id;active=index~=cancelAt;
    end
    function [status,reply]=fixture(url,body)
        assert(strcmp(url,'https://openrouter.ai/api/v1/chat/completions'));
        if isempty(seen)
            assert(strcmp(body.model,'openrouter/free')&&~isfield(body,'models'));
            id='google/gemma-4-31b-it:free';
            if sequence(1)>=400||ismember(sequence(1),[-10 0]),id='openrouter/free';end
        else
            assert(~isfield(body,'model')&&all(endsWith(body.models,':free')));
            assert(~any(ismember(body.models,seen))&&strcmp(body.models{1},steps{end}));
            id=body.models{end};
        end
        assert(isequal(body.provider.max_price,struct('prompt',0,'completion',0,'request',0)));
        assert(numel(body.messages)==1&&strcmp(body.messages{1}.content,prompt));
        assert(~contains(jsonencode(body),'PRIVATE_MARKER'));
        seen{end+1}=id;code=sequence(numel(seen));
        status=200;reply.model=id;reply.usage.cost=0;
        reply.choices.message.content='تفسير تجريبي';reply.choices.finish_reason='stop';
        switch code
            case 200,return
            case 0,error('PRIVATE_MARKER');
            case -1,reply.choices=[];
            case -2,reply.choices.message.content=' ';
            case -3,reply.choices.finish_reason='length';reply.choices.message.content='PRIVATE_MARKER';
            case -4,reply.usage.cost=1;
            case -5,reply.error.code=429;
            case -6,reply.choices.message.content='Bearer PRIVATE_MARKER';
            case -7,error('EDL:Key','PRIVATE_MARKER');
            case -8,reply.choices=rmfield(reply.choices,'finish_reason');
            case -9,reply.choices.message.content=[];
            case -10,reply=[];
            case -11,reply.choices.finish_reason='content_filter';
            case -13,reply.choices.message.content='القيمة المستهدفة 2 لم تُحقَّق.';
            case -14,reply.choices.message.content='الفاصل بين محاكاة القياس والاستقرار يبين أن التوافر مستقر.';
            case -15,reply.choices.message.content='فاصل الثقة لا يثبت الاستقرار.';
            case -12,status=429;reply.error.code=429;reply.error.metadata.raw='temporarily rate-limited upstream';
            otherwise,status=code;reply=struct('error','PRIVATE_MARKER');
        end
    end
end
%%@EDL:+edl/explainWindow.m
function [w,view]=explainWindow(o,show)
%% A snapshot of the completed study. Opening it never reads a key or sends data.
if nargin<2,show=true;end
[summary,prompt]=edl.interpret(o);
ink=[.07 .18 .26];teal=[.015 .43 .39];muted=[.24 .32 .41];
w=uifigure('Visible','off','Name','تفسير النتائج  |  Engineering Decision Lab',...
    'Position',[100 85 830 560],'Color',[.95 .97 .98]);
root=uigridlayout(w,[3 1],'RowHeight',{32,'1x',28},'Padding',[14 10 14 10]);
heading(root,['تفسير النتائج    •    ' o.action],ink,17);
tabs=uitabgroup(root);
local=uitab(tabs,'Title','الشرح المحلي');
ai=uitab(tabs,'Title','OpenRouter  |  مجاني');
copilot=uitab(tabs,'Title','MATLAB Copilot');
note=heading(root,'راجع القيم في تقرير MATLAB قبل اعتماد أي قرار.',muted,13);
g=panel(local,{30,'1x'});
heading(g,'قراءة مباشرة للحسابات  •  تعمل بلا مفتاح أو اتصال خارجي',teal,15);
brief=readout(g,summary);
g=panel(ai,{26,28,95,36,23,'1x'});
heading(g,'نماذج مجانية فقط  •  حتى 3 محاولات تلقائية بنماذج مختلفة عند تعذّر الحصول على رد كامل',teal,14);
heading(g,'عند الإرسال، يتلقى OpenRouter ومزوّدو النماذج المستخدمة الملخص نفسه. راجع الأرقام قبل مشاركتها.',ink,13);
preview=readout(g,splitLines(prompt));
tools=uigridlayout(g,[1 3],'ColumnWidth',{'1x',190,190},'Padding',[0 0 0 0]);
keyStatus=heading(tools,'المفتاح خاص بكل مستخدم.',muted,12);
editKey=control(tools,'إدخال المفتاح أو تغييره',@configureKey,ink);
send=control(tools,'إرسال وطلب التفسير',@explain,teal);
source=heading(g,'رد النموذج  •  قد يخطئ في تفسير الأرقام',muted,12);
response=readout(g,{'لم يُرسل أي طلب.'});
g=panel(copilot,{30,45,'1x',35});
heading(g,'نص جاهز لمحادثة MATLAB Copilot',teal,15);
heading(g,'انسخ النص والصقه في Copilot Chat من تبويب Home ثم أرسله. يتطلب ذلك توفر Copilot في حسابك.',ink,13);
copilotText=readout(g,splitLines(prompt));
control(g,'نسخ النص إلى الحافظة',@copyPrompt,ink);
tabs.SelectedTab=local;
view=struct('tabs',tabs,'local',local,'brief',brief,'preview',preview,...
    'response',response,'send',send,'copilotText',copilotText);
if show,w.Visible='on';end
    function copyPrompt(~,~)
        try
            clipboard('copy',prompt);
            note.Text='تم النسخ. الصق النص في Copilot Chat. يمكنك أيضًا تحديد النص ونسخه يدويًا.';
        catch
            note.Text='حدّد النص أعلاه وانسخه يدويًا إلى Copilot Chat.';
        end
    end
    function configureKey(~,~)
        %% The vault asks for a hidden value and persists it outside the project.
        if verLessThan('matlab','24.1')
            keyStatus.Text='يتطلب مربع المفتاح R2024a أو أحدث.';
            note.Text='للإصدارات الأقدم اضبط متغير البيئة OPENROUTER_API_KEY خارج المشروع.';
            return
        end
        try
            setSecret('EDL_OPENROUTER_API_KEY','Overwrite',true);
            if isvalid(w)
                keyStatus.Text='راجع مفتاحك في خزنة MATLAB.';
                if isSecret('EDL_OPENROUTER_API_KEY'),keyStatus.Text='يوجد مفتاح في خزنة MATLAB.';end
            end
        catch
            if isvalid(w),keyStatus.Text='لم يُحفظ مفتاح جديد.';end
        end
    end
    function explain(~,~)
        send.Enable='off';editKey.Enable='off';
        guard=onCleanup(@enableControls);
        try
            vault=~verLessThan('matlab','24.1');
            if ~(vault&&isSecret('EDL_OPENROUTER_API_KEY'))&&isempty(getenv('OPENROUTER_API_KEY'))
                configureKey([],[]);
                if ~isvalid(w)||~vault||~isSecret('EDL_OPENROUTER_API_KEY'),return;end
            end
        catch
            if isvalid(w),keyStatus.Text='تعذر الوصول إلى خزنة MATLAB.';end
            return
        end
        try
            [result,model,attempt]=edl.freeExplain(prompt,[],@showAttempt);
            if ~isvalid(w),return;end
            response.Value=splitLines(result);
            source.Text=sprintf('OpenRouter  •  %s  •  المحاولة %d  •  راجع الأرقام في التقرير.',model,attempt);
        catch ex
            if ~isvalid(w),return;end
            source.Text='تعذر إكمال التفسير الخارجي. الشرح المحلي متاح.';
            msg='تعذر إتمام الطلب. أعد المحاولة لاحقًا.';
            if startsWith(ex.identifier,'EDL:'),msg=ex.message;end
            response.Value={msg};
        end
    end
    function active=showAttempt(n,total,model,reason)
        active=isvalid(w);
        if ~active,return;end
        if n>1,model='نموذج مجاني بديل';end
        source.Text=sprintf('OpenRouter  •  %s  •  المحاولة %d من %d',model,n,total);
        if n==1
            msg='بانتظار التفسير. قد يستغرق الرد أكثر من دقيقة.';
        elseif strcmp(reason,'EDL:Conflict')
            msg='تعارض الرد مع نتيجة الحساب. نطلب تفسيرًا من نموذج مجاني آخر.';
        elseif strcmp(reason,'EDL:Reply')
            msg='الرد السابق فارغ أو غير مكتمل. نعيد الطلب تلقائيًا بنموذج مجاني آخر.';
        else
            msg='تعذّر إكمال الطلب السابق. نجرّب نموذجًا مجانيًا آخر تلقائيًا.';
        end
        response.Value={msg};drawnow;
        active=isvalid(w);
    end
    function enableControls()
        if isvalid(w),send.Enable='on';editKey.Enable='on';end
    end
end
function g=panel(parent,rows)
g=uigridlayout(parent,[numel(rows) 1],'RowHeight',rows,'RowSpacing',6,'Padding',[12 9 12 9]);
end
function h=heading(p,t,c,s)
h=uilabel(p,'Text',t,'FontColor',c,'FontSize',s,'Interpreter','none','WordWrap','on');
end
function h=readout(p,v)
h=uitextarea(p,'Value',v,'Editable','off','FontSize',14,'FontColor',[.07 .18 .26]);
end
function h=control(p,t,cb,c)
h=uibutton(p,'Text',t,'ButtonPushedFcn',cb,'BackgroundColor',c,'FontColor',[1 1 1],'FontSize',14);
end
function lines=splitLines(t)
lines=regexp(t,'\r\n|\n|\r','split')';
end
%%@EDL:+edl/exportRun.m
function folder=exportRun(o,parent,fig)
%% Retain exact inputs, decisions, uncertainty, clocks, raw observations and provenance.
if nargin<2,parent=pwd;end
assert(isfolder(parent),'Choose a writable parent directory.');
[~,id]=fileparts(tempname(parent));
destination=fullfile(parent,['EDL_' datestr(now,'yyyymmdd_HHMMSS') '_' id]);
%% Publish only a complete export. A failed plot or write leaves no partial report.
folder=tempname(parent);
[ok,msg]=mkdir(folder);assert(ok&&isempty(msg),'Cannot create export directory: %s',msg);
cleanup=onCleanup(@()removeTemporary(folder));
if isfield(o.model,'callback')&&isa(o.model.callback,'function_handle')
    o.model.callback=func2str(o.model.callback);
end
[textModel,jsonModel]=edl.encode(o.model);
edl.writeText(fullfile(folder,'model.json'),textModel);
save(fullfile(folder,'result.mat'),'o','-v7');
jsonResult=o;jsonResult.model=jsonModel;
edl.writeText(fullfile(folder,'result.json'),jsonencode(jsonResult));
if isfield(o,'result')
    z=o.result.run;fn=fieldnames(z.samples);V=zeros(z.n,numel(fn));
    for i=1:numel(fn),V(:,i)=z.samples.(fn{i});end
    csvFile(fullfile(folder,'samples.csv'),fn,V);
    if strcmp(o.action,'optimize')
        h=o.search.history; names=o.search.names;v=zeros(numel(h),numel(names)+3);
        for i=1:numel(h)
            for j=1:numel(names),v(i,j)=h(i).x.(names{j});end
            v(i,end-2:end)=[h(i).objective h(i).feasible h(i).violation];
        end
        labels={'objective_value','is_feasible','violation_sum'};
        csvFile(fullfile(folder,'search.csv'),[decisionLabels(names,labels) labels],v);
    end
elseif strcmp(o.action,'compare')
    fn=fieldnames(o.model.metrics); decisions=fieldnames(o.model.variables); constants=fieldnames(o.model.constants);
    labels={'index','seed','mean','lo','hi','delta','deltaLo','deltaHi','adjustedDelta','adjustedLo','adjustedHi',...
        'duration','warmup','steps'};
    for i=1:numel(decisions),labels{end+1}=['x_' decisions{i}];end
    for i=1:numel(constants),labels{end+1}=['constant_' constants{i}];end
    for j=1:numel(fn)
        k=fn{j};v=zeros(numel(o.rows),numel(labels));
        for i=1:numel(o.rows)
            b=o.rows(i);v(i,1:14)=[i b.seed b.intervals.(k) b.difference.(k) b.adjusted.(k) b.duration b.warmup b.steps];
            for h=1:numel(decisions),v(i,14+h)=b.x.(decisions{h});end
            for h=1:numel(constants),v(i,14+numel(decisions)+h)=b.constants.(constants{h});end
        end
        name=['compare_' k '.csv'];
        if sum(strcmpi(k,fn))>1,name=sprintf('compare_%d_%s.csv',j,k);end
        csvFile(fullfile(folder,name),labels,v);
    end
else
    fn=fieldnames(o.model.variables);
    metrics={};
    if strcmp(o.action,'noise')
        labels={'seed','runs','budget','search','confirmation','feasible','evaluations','seconds','checkSeed','analytic'};
    else
        labels={'input','objective','feasible','certified','seed','runs'};
        metrics=fieldnames(o.model.metrics);
    end
    metricLabels=cell(1,numel(metrics));
    for j=1:numel(metrics),metricLabels{j}=['metric_' metrics{j}];end
    v=zeros(numel(o.rows),numel(labels)+numel(fn)+numel(metrics));
    for i=1:numel(o.rows)
        for j=1:numel(labels),v(i,j)=o.rows(i).(labels{j});end
        for j=1:numel(fn),v(i,numel(labels)+j)=o.rows(i).x.(fn{j});end
        for j=1:numel(metrics),v(i,numel(labels)+numel(fn)+j)=o.rows(i).metrics.(metrics{j});end
    end
    csvFile(fullfile(folder,[o.action '.csv']),[labels decisionLabels(fn,[labels metricLabels]) metricLabels],v);
end
img='';
if nargin>2&&~isempty(fig)
    picture=fullfile(folder,'chart.png');
    if isa(fig,'matlab.ui.control.Image')
        pixels=fig.UserData;
        assert(isa(pixels,'uint8') && ndims(pixels)==3 && size(pixels,3)==3,'The chart has not been rendered.');
        imwrite(pixels,picture,'png');
    else
        exportgraphics(fig,picture,'Resolution',180);
    end
    check=imread(picture);
    assert(~isempty(check)&&max(check(:))>min(check(:)),'The exported chart is blank.');
    img='<img src="chart.png" alt="Study plot">';
end
a=edl.report(o);
html=['<!doctype html><html lang="ar" dir="rtl"><meta charset="utf-8"><title>Engineering Decision Lab</title>' ...
    '<style>body{margin:36px auto;max-width:900px;color:#152f45;padding:0 25px;font:16px/1.7 Arial,sans-serif}' ...
    'header{background:#102f43;color:white;padding:17px 24px;border-radius:10px;letter-spacing:2px}' ...
    'h2{color:#08685e;border-bottom:2px solid #a1d9cd;padding-bottom:6px;break-after:avoid;font-size:21px}' ...
    'p{margin:6px 0;overflow-wrap:anywhere;white-space:pre-wrap}p[dir=ltr]{font:14px/1.55 monospace;background:#f2f6f7;padding:8px;border-left:3px solid #168475}' ...
    'img{max-width:100%;}@media print{body{margin:0}p{break-inside:avoid}}</style><body>' ...
    '<header dir="ltr">EDL &nbsp; / &nbsp; ENGINEERING DECISION LAB</header>'];
for j=1:numel(a)
    s=char(a{j});s=strrep(strrep(strrep(s,'&','&amp;'),'<','&lt;'),'>','&gt;');
    if startsWith(s,'# ')
        line=['<h2>' s(3:end) '</h2>'];
    elseif ~isempty(regexp(s,'^[A-Za-z0-9{|(]','once'))
        line=['<p dir=ltr>' s '</p>'];
    else
        line=['<p>' s '</p>'];
    end
    html=[html line newline];
    if j==2,html=[html img];end
end
edl.writeText(fullfile(folder,'report.html'),[html '</body></html>']);
assert(~isfolder(destination)&&~isfile(destination),'Export destination already exists.');
[ok,msg]=movefile(folder,destination); assert(ok,'Cannot finalize export: %s',msg);
folder=destination;
end
function removeTemporary(path)
if isfolder(path),rmdir(path,'s');end
end
function names=decisionLabels(names,labels)
%% Avoid duplicate CSV headers when a decision is named seed, objective, etc.
names=names(:)';
for i=1:numel(names)
    while any(strcmp(names{i},[labels names(1:i-1)])),names{i}=['x_' names{i}];end
end
end
function csvFile(path,labels,v)
fid=fopen(path,'w');assert(fid>=0,'Cannot write CSV.');
fmt=[repmat('%.17g,',1,size(v,2)-1) '%.17g\n'];
try
    fprintf(fid,'%s\n',strjoin(labels,','));
    fprintf(fid,fmt,v');
    [msg,code]=ferror(fid);
    assert(code==0,'Cannot write CSV: %s',msg);
catch ex
    fclose(fid);rethrow(ex);
end
assert(fclose(fid)==0,'Cannot finish writing CSV.');
end
%%@EDL:+edl/expr.m
function value=expr(s,env)
%% Compile once to postfix, then evaluate only the allowed vector operations.
persistent keys codes
if ~isstruct(s)
    %% Validate before formatting. A complex value can lose its imaginary part,
    %% and converting a numeric vector to char can change it into an expression.
    if isnumeric(s)
        if ~isscalar(s) || ~isreal(s) || ~isfinite(s)
            error('EDL:Expression','A numeric expression must be a finite real scalar.');
        end
        s=sprintf('%.17g',s);
    elseif isstring(s) && isscalar(s)
        s=char(s);
    elseif ~ischar(s) || ~isrow(s)
        error('EDL:Expression','Enter a single expression as text or a numeric scalar.');
    end
    if isempty(keys), keys={}; codes={}; end
    hit=find(strcmp(keys,s),1);
    if isempty(hit)
        code=compileText(s);
        if numel(keys)>=512, keys=keys(257:end); codes=codes(257:end); end
        keys{end+1}=s; codes{end+1}=code;
    else
        code=codes{hit};
    end
else
    code=s;
end
if nargin==1, value=code; return; end
stack=cell(1,numel(code.tokens)); j=0;
for i=1:numel(code.tokens)
    t=code.tokens{i}; ar=code.arity(i);
    if ar==0
        if ~isnan(code.num(i))
            z=code.num(i);
        else
            if ~isfield(env,t), error('EDL:Name','Unknown symbol "%s" in %s',t,code.source); end
            z=env.(t);
        end
    elseif ar==1
        a=stack{j};
        switch t
            case 'neg', z=-a;
            case 'pos', z=a;
            case 'abs', z=abs(a);
            case 'sqrt',z=sqrt(a);
            case 'exp', z=exp(a);
            case 'log', z=log(a);
            case 'sin', z=sin(a);
            case 'cos', z=cos(a);
            case 'floor',z=floor(a);
            case 'ceil',z=ceil(a);
            case 'round',z=round(a);
        end
    elseif ar==2
        a=stack{j-1}; b=stack{j};
        switch t
            case '+', z=a+b;
            case '-', z=a-b;
            case '*', z=a.*b;
            case '/', z=a./b;
            case '^', z=a.^b;
            case 'min',z=min(a,b);
            case 'max',z=max(a,b);
            case '==',z=double(a==b);
            case '!=',z=double(a~=b);
            case '>=',z=double(a>=b);
            case '<=',z=double(a<=b);
            case '<',z=double(a<b);
            case '>',z=double(a>b);
        end
    else
        choose=stack{j-2}~=0;
        z=choose.*stack{j-1}+(~choose).*stack{j};
    end
    if ~isnumeric(z) || ~isreal(z) || any(~isfinite(z(:)))
        error('EDL:Domain','Invalid real result in %s (at %s)',code.source,t);
    end
    j=j+1-ar; stack{j}=z;
end
value=stack{1};
end

function code=compileText(s)
assert(isrow(s) && numel(s)<=2000,'Expression empty or too long.');
u=regexprep(strrep(strrep(s,'**','^'),'~=','!='),'\.([*/^])','$1');
pat='(?:\d+\.?\d*|\.\d+)(?:[Ee][+-]?\d+)?|[A-Za-z][A-Za-z_0-9]*|>=|<=|==|!=|[+\-*/^(),<>]|\s+';
a=regexp(u,pat,'match');
assert(strcmp([a{:}],u),'Unsupported character in expression.');
a=a(~cellfun(@(q)isempty(strtrim(q)),a));
assert(~isempty(a) && numel(a)<=500,'Empty expression or too many tokens.');
[r,k,ar]=parsePart(a,1,1,0);
assert(k==numel(a)+1,'Unexpected symbol or chained comparison.');
num=nan(size(ar));
for i=find(ar==0)
    if ~isletter(r{i}(1))
        num(i)=str2double(r{i}); assert(isfinite(num(i)),'Invalid number.');
    end
end
code=struct('tokens',{r},'arity',ar,'num',num,'source',s);
end

function [r,k,ar]=parsePart(a,k,p,depth)
assert(depth<=80 && k<=numel(a),'Missing operand or excessive nesting.');
t=a{k}; k=k+1;
if any(strcmp(t,{'+','-'}))
    [r,k,ar]=parsePart(a,k,4,depth+1);
    if t=='-', r{end+1}='neg'; else, r{end+1}='pos'; end
    ar(end+1)=1;
elseif strcmp(t,'(')
    [r,k,ar]=parsePart(a,k,1,depth+1);
    assert(k<=numel(a) && strcmp(a{k},')'),'Missing closing parenthesis.'); k=k+1;
elseif isletter(t(1)) && k<=numel(a) && strcmp(a{k},'(')
    if any(strcmp(t,{'abs','exp','sqrt','log','cos','sin','ceil','floor','round'})), n=1;
    elseif any(strcmp(t,{'min','max'})), n=2;
    elseif strcmp(t,'where'), n=3;
    else, error('EDL:Function','Unsupported function %s',t);
    end
    r={}; ar=[];
    for b=1:n
        if b>1, assert(k<=numel(a) && strcmp(a{k},','),'Missing function argument.'); end
        [rhs,k,ra]=parsePart(a,k+1,1,depth+1);
        r=[r rhs]; ar=[ar ra];
    end
    assert(k<=numel(a) && strcmp(a{k},')'),'Check function argument count.');
    k=k+1; r{end+1}=t; ar(end+1)=n;
else
    assert(isletter(t(1))||isfinite(str2double(t)),'Expected a numeric value or name.');
    r={t}; ar=0;
end
comp=false;
while k<=numel(a)
    op=a{k};
    switch op
        case {'==','!=','>=','<=','<','>'}, q=1;
        case {'+','-'}, q=2;
        case {'*','/'}, q=3;
        case '^',q=5;
        otherwise, break
    end
    if q<p, break; end
    if q==1, assert(~comp,'Split chained comparisons.'); comp=true; end
    [right,k,ra]=parsePart(a,k+1,q+(q~=5),depth+1);
    r=[r right {op}]; ar=[ar ra 2];
end
end
%%@EDL:+edl/formulation.m
function a=formulation(m)
%% Build the mathematical description from the executable inputs, not the title.
a={'# حدود النظام وافتراضاته',m.description,m.domain,m.units,m.assumptions,m.laws,...
    '# متغيرات القرار ومدخلات النموذج'};
f=fieldnames(m.variables);
for i=1:numel(f)
    k=f{i};v=m.variables.(k);
    a{end+1}=sprintf('%.9g <= %s <= %.9g    (%s)',v{1},k,v{2},v{3});
end
a{end+1}=['constants = ' jsonencode(m.constants)];
a{end+1}=['baseline = ' jsonencode(m.baseline)];
if ~isempty(fieldnames(m.random))
    a{end+1}=['Independent inputs per replication = ' jsonencode(m.random)];
end
if isfield(m,'callback')
    a{end+1}='# دالة MATLAB خارجية. أعد ربط الكود الموثوق عند الاستيراد.';
    if isa(m.callback,'function_handle'),a{end+1}=func2str(m.callback);else,a{end+1}=m.callback;end
elseif ~isempty(m.events)
    a{end+1}='# نموذج الأحداث وساعات الانتقال';
    a{end+1}='GSMP   (S, E, E(s), F, T, reset, x0)';
    a{end+1}=['State bounds [initial, maximum] = ' jsonencode(m.states)];
    a{end+1}=sprintf('Measurement [%.8g, %.8g)   T = %.8g',m.warmup,m.warmup+m.duration,m.duration);
    a{end+1}='الحالة تبدأ عند القيمة الأولى وحدها الأدنى صفر. التحديثات تقرأ الحالة السابقة معًا.';
    for i=1:numel(m.events)
        e=m.events(i); val=asText(e.value);
        switch e.clock
            case 'rate',law=['Exp(rate = ' val '), rate = 0 disables'];
            case 'fixed',law=['fixed delay = ' val];
            case 'weibull',law=sprintf('Weibull(shape = %.8g, scale = %s)',e.shape,val);
        end
        a{end+1}=sprintf('E%d  %s   enabled if (%s) > 0',i,e.name,asText(e.enabled));
        a{end+1}=['F = ' law '    T(s) = ' jsonencode(e.set)];
    end
    a{end+1}='يفوز أقصر زمن متبقٍ، والتعادل يحسمه ترتيب القائمة قبل إعادة تقييم شروط التفعيل.';
    a{end+1}='تتجدد الساعة الأسية بعد الانتقال. تبقى الساعات الأخرى ما دامت مفعلة، وتُسحب من جديد بعد وقوع الحدث أو إعادة التفعيل.';
    a{end+1}='Y = integral r(X(t)) dt / T   over the measurement interval';
    if all(strcmp({m.events.clock},'rate'))&&isempty(fieldnames(m.random))
        a{end+1}='CTMC: Q(i,j) = sum of rates i -> j,  Q(i,i) = -sum of outgoing rates';
        a{end+1}='p(t) = p(0) exp(Q t)    |    pi Q = 0, sum(pi) = 1';
    end
elseif ~isempty(m.matrix)
    a{end+1}='# انتقالات ماركوف المتقطعة';
    [~,serializable]=edl.encode(m);
    a{end+1}=['P = ' jsonencode(serializable.matrix)];
    a{end+1}=sprintf('p(%d) = e_%d P^%d.  Terminal reward, not a time average.',m.steps,m.initial,m.steps);
else
    a{end+1}='# معادلات مباشرة';
    if ~isempty(fieldnames(m.random)),a{end+1}='Monte Carlo: estimate each E[g(x,U)] before evaluating the objective.';end
end
f=fieldnames(m.metrics);
for i=1:numel(f),a{end+1}=[f{i} ' = ' asText(m.metrics.(f{i}))];end
a{end+1}='# الهدف والقيود';
a{end+1}=[m.sense '   ' asText(m.objective) '    |    horizon = ' m.horizon];
g=edl.residuals(m);
for i=1:numel(g),a{end+1}=[g{i} ' >= 0'];end
if ~isempty(m.chance.metric)
    a{end+1}=['One-sided lower probability limit: ' jsonencode(m.chance)];
end
a{end+1}='# مرجع التحقق وملاحظات الباحث';
a{end+1}=m.validation;a{end+1}=m.notes;
if isfield(m,'sourceLinks'),a{end+1}=jsonencode(m.sourceLinks);end
a=a(~cellfun(@isempty,a))';
end
function t=asText(s)
if isnumeric(s),t=num2str(s,16);else,t=char(s);end
end
%%@EDL:+edl/freeExplain.m
function [answer,model,attempt]=freeExplain(prompt,transport,progress)
%% At most three requests per click, with one preview and no paid routes.
assert(ischar(prompt)&&isrow(prompt)&&~isempty(strtrim(prompt))&&numel(prompt)<=6000,...
    'EDL:Prompt','ملخص النتيجة فارغ أو طويل جدًا.');
if nargin<2||isempty(transport),transport=@request;end
if nargin<3,progress=[];end
endpoint='https://openrouter.ai/api/v1/chat/completions';
%% Start with the free router. Explicit fallback groups are disjoint, even on a timeout.
routes={{'openrouter/free'},...
    {'nvidia/nemotron-3.5-lightning:free','google/gemma-4-31b-it:free','particle-ai/particle-1:free'},...
    {'nvidia/nemotron-3-ultra-550b-a55b:free','google/gemma-4-26b-a4b-it:free','z-ai/glm-5.3:free'}};
seen={};
body.provider.max_price=struct('prompt',0,'completion',0,'request',0);
body.messages={struct('role','user','content',prompt)};
body.stream=false;
body.max_tokens=3200;
reason='';
for attempt=1:numel(routes)
    candidates=routes{attempt};
    candidates=candidates(~ismember(regexprep(candidates,':free$',''),seen));
    assert(~isempty(candidates)&&all(endsWith(candidates,':free')|strcmp(candidates,'openrouter/free')),...
        'EDL:FreeOnly','لا توجد نماذج مجانية متاحة.');
    payload=body;
    if numel(candidates)==1
        payload.model=candidates{1};
    else
        %% OpenRouter can select another listed endpoint if a provider is busy.
        payload.models=candidates;
    end
    if ~isempty(progress)&&~progress(attempt,numel(routes),candidates{1},reason)
        error('EDL:Cancelled','أُغلقت نافذة التفسير.');
    end
    try
        [status,data]=sendOnce(transport,endpoint,payload);
        model=candidates{1};
        if isstruct(data)&&isscalar(data)&&isfield(data,'model')&&ischar(data.model)&&...
                isrow(data.model)&&~isempty(regexp(data.model,'^[a-zA-Z0-9_./:+-]{1,150}$','once'))
            model=data.model;
        elseif numel(candidates)>1
            model='OpenRouter (free)';
        end
        actual=regexprep(model,':free$','');
        duplicate=any(strcmp(seen,actual));
        seen=[seen regexprep(candidates,':free$','') {actual}];
        answer=validateReply(status,data,model);
        if duplicate,incomplete();end
        if contradictsStudy(prompt,answer)
            error('EDL:Conflict','تعارض التفسير مع نتيجة MATLAB. راجع الشرح المحلي وتقرير الحسابات.');
        end
        return
    catch problem
        %% User, account, cost and policy errors must never trigger another request.
        retryable={'EDL:Reply','EDL:Conflict','EDL:Network','EDL:Unavailable','EDL:Temporary'};
        if attempt==numel(routes)||~any(strcmp(problem.identifier,retryable))
            rethrow(problem);
        end
        reason=problem.identifier;
    end
end
end

function [status,data]=sendOnce(transport,endpoint,body)
%% Never display raw network exceptions, request headers or provider error bodies.
try
    [status,data]=transport(endpoint,body);
catch problem
    if strcmp(problem.identifier,'EDL:Key')
        error('EDL:Key','أدخل مفتاح OpenRouter صالحًا أو غيّره ثم أعد المحاولة.');
    end
    error('EDL:Network','تعذر الاتصال بـ OpenRouter. تحقق من الاتصال أو استخدم الشرح المحلي.');
end
if status==200 && isstruct(data) && isscalar(data) && isfield(data,'error')
    status=502;
    if isstruct(data.error)&&isscalar(data.error)&&isfield(data.error,'code')&&...
            isnumeric(data.error.code)&&isscalar(data.error.code)
        status=data.error.code;
    end
end
end

function answer=validateReply(status,data,model)
switch status
    case 200
        %% Validate the answer before displaying any provider content.
    case {401,403}
        error('EDL:Denied','رفضت الخدمة الطلب. راجع المفتاح وصلاحياته وإعدادات الخصوصية.');
    case 429
        %% Only a provider-specific, explicitly temporary limit is eligible for failover.
        if isstruct(data)&&isscalar(data)&&isfield(data,'error')&&isstruct(data.error)&&...
                isscalar(data.error)&&isfield(data.error,'metadata')&&...
                isstruct(data.error.metadata)&&isscalar(data.error.metadata)&&...
                isfield(data.error.metadata,'raw')&&ischar(data.error.metadata.raw)&&...
                isrow(data.error.metadata.raw)&&contains(lower(data.error.metadata.raw),'temporarily rate-limited upstream')
            error('EDL:Unavailable','المزوّد مشغول مؤقتًا. الشرح المحلي متاح.');
        end
        error('EDL:Limit','بلغت حد الطلبات المجانية. جرّب لاحقًا أو اقرأ الشرح المحلي.');
    case 402
        error('EDL:FreeOnly','تعذر تنفيذ الطلب المجاني. لم يُطلب نموذج مدفوع.');
    case {404,503}
        error('EDL:Unavailable','النموذج المجاني غير متاح الآن. الشرح المحلي متاح.');
    case {408,500,502,504}
        error('EDL:Temporary','تأخر المزوّد أو تعذّر إكمال الطلب. الشرح المحلي متاح.');
    otherwise
        error('EDL:Provider','لم تكتمل الاستجابة. يبقى الشرح المحلي متاحًا.');
end
if ~isstruct(data)||~isscalar(data),incomplete();end
if isfield(data,'usage')&&isstruct(data.usage)&&isfield(data.usage,'cost')
    if ~isscalar(data.usage),error('EDL:Cost','تعذر التحقق من التكلفة.');end
    cost=data.usage.cost;
    if ~isempty(cost)&&~(isnumeric(cost)&&isscalar(cost)&&cost==0)
        error('EDL:Cost','أبلغ المزوّد عن تكلفة غير متوقعة. راجع سجل الاستخدام قبل تكرار الطلب.');
    end
end
if ~isfield(data,'choices')||isempty(data.choices),incomplete();end
c=data.choices;
if iscell(c),c=c{1};else,c=c(1);end
if ~isstruct(c)||~isscalar(c)||~isfield(c,'finish_reason'),incomplete();end
if isequal(c.finish_reason,'content_filter')||isequal(c.finish_reason,'refusal')
    error('EDL:Filtered','لم يسمح المزوّد بعرض الرد. الشرح المحلي متاح.');
end
if ~isequal(c.finish_reason,'stop')||~isfield(c,'message')||...
        ~isstruct(c.message)||~isscalar(c.message)||~isfield(c.message,'content')
    incomplete();
end
raw=c.message.content;
if isstring(raw)&&isscalar(raw)&&~ismissing(raw),raw=char(raw);end
if ~ischar(raw)||~isrow(raw)||isempty(strtrim(raw))||numel(raw)>16000,incomplete();end
answer=strtrim(raw);
if ~isempty(regexpi([answer ' ' model],'sk-or-|Bearer\s','once'))
    error('EDL:Unsafe','تعذّر عرض الرد بأمان. الشرح المحلي متاح.');
end
end

function conflict=contradictsStudy(prompt,answer)
%% Narrow language checks for explicit reversals. Never infer correctness from fluency.
t=regexprep(answer,'[ـً-ٟ]','');
t=regexprep(t,'\s+',' ');
conflict=false;
if contains(prompt,'اجتاز القرار القيود المعتمدة')
    terms={'(?:القيمة المستهدفة|دالة الهدف|الهدف المطلوب|قيمة الهدف)[^.!؟،؛]{0,28}(?:لم (?:ي|ت)تحقق|لم (?:ي|ت)حقق|غير محقق)',...
        'لم (?:ي|ت)تحقق (?:القيمة المستهدفة|قيمة الهدف|دالة الهدف)',...
        '(?:القرار|الحل) (?:غير مستوف|لا يحقق (?:القيود|الشرط)|لم يجتز القيود)'};
    conflict=any(cellfun(@(pattern)~isempty(regexp(t,pattern,'once')),terms));
end
if ~conflict&&contains(prompt,'لا يُستدل به على الاستقرار')
    parts=regexp(t,'[.؟!؛،]','split');
    for k=1:numel(parts)
        clause=parts{k};
        if ~contains(clause,'الفاصل')&&~contains(clause,'فاصل الثقة'),continue;end
        if ~isempty(regexp(clause,'(?:^|\s)(?:ولا|فلا|لا|لم|لن|ليس|دون|غير|عدم|ما لم)\s','once')),continue;end
        if ~isempty(regexp(clause,'(?:يثبت|يؤكد|يعني|يبين|يدل على)[^.!؟،؛]{0,48}(?:مستقر|استقرار)','once'))
            conflict=true;return
        end
    end
end
end

function incomplete()
error('EDL:Reply','تعذّر الحصول على رد كامل من النماذج المجانية. الشرح المحلي متاح.');
end

function [code,data]=request(endpoint,body)
%% Resolve the key only here. Never place it in the app, model, prompt or exported report.
name='EDL_OPENROUTER_API_KEY';
try
    if ~verLessThan('matlab','24.1') && isSecret(name)
        key=strtrim(char(getSecret(name)));
    else
        key=strtrim(getenv('OPENROUTER_API_KEY'));
    end
catch
    error('EDL:Key','Key unavailable.');
end
if isempty(regexp(key,'^sk-or-[a-zA-Z0-9_.-]+$','once'))
    error('EDL:Key','Key unavailable.');
end
import matlab.net.http.*
headers=[HeaderField('Authorization',['Bearer ' key]),...
    HeaderField('Content-Type','application/json; charset=utf-8'),...
    HeaderField('Accept','application/json')];
%% Supply UTF-8 bytes explicitly. Refuse redirects and keep TLS checks enabled.
payload=MessageBody();
payload.Payload=unicode2native(jsonencode(body),'UTF-8');
req=RequestMessage('POST',headers,payload);
options=HTTPOptions('MaxRedirects',0,'ConnectTimeout',12,'ResponseTimeout',65);
reply=req.send(matlab.net.URI(endpoint),options);
code=double(reply.StatusCode);data=[];
if any(code==[200 429])
    try
        data=reply.Body.Data;
        if isa(data,'uint8'),data=native2unicode(data(:)','UTF-8');end
        if ischar(data)||isstring(data),data=jsondecode(data);end
    catch
        data=[];
    end
end
end
%%@EDL:+edl/gallery.m
function g=gallery(parent,names,open,begin,importStudy,resume)
%% Course landing page. No study is preloaded or run.
night=[9 24 33]/255;paper=[17 41 52]/255;card=[23 55 69]/255;
mint=[165 240 222]/255;soft=[187 208 217]/255;white=[1 1 1];
pane=uipanel(parent,'BorderType','none','Units','normalized','Position',[0 0 1 1],'BackgroundColor',night);
outer=grid(pane,{'1x'},{40,120,32,'1x',24},night,[24 13 24 12]);
bar=grid(outer,{125,105,120,'1x',230},{'1x'},night,[0 0 0 0]);
cmd(bar,'استيراد نموذج',importStudy,card,white,13);
again=cmd(bar,'متابعة',resume,card,mint,13);again.Enable='off';
cmd(bar,'دليل المراحل',@guide,card,white,13);
txt(bar,'EE703    /    ENGINEERING DECISION LAB',13,soft,'center');
txt(bar,'مختبر القرار الهندسي',21,white,'right');
hero=grid(outer,{200,'1x'},{22,36,22},paper,[22 10 24 10]);
create=cmd(hero,'إنشاء جديد',@newScreen,mint,night,18);
create.Layout.Row=[1 3];create.Layout.Column=1;
place(txt(hero,'النمذجة والمحاكاة والأمثلية',14,mint,'right'),1,2);
headline=place(txt(hero,'من النموذج إلى القرار',26,white,'right'),2,2);
sub=place(txt(hero,'ابدأ بمسألتك أو افتح أحد النماذج أدناه لتعدّل بياناته وتختبر قرارك.',14,soft,'right'),3,2);
strip=grid(outer,{180,'1x'},{'1x'},night,[0 0 0 0]);
count=txt(strip,sprintf('%02d    /    MODELS',numel(names)),13,mint,'left');
section=txt(strip,'استكشف النماذج الجاهزة',18,white,'right');
deck=grid(outer,{'1x'},{'1x'},night,[0 0 0 0]);
cards=layer(deck,night);
tiles=grid(cards,{'1x','1x','1x'},repmat({'1x'},1,ceil(numel(names)/3)),night,[0 0 0 0]);
buttons=cell(size(names));
for k=1:numel(names)
    title=regexprep(names{k},'^\s*\d+\s+','');
    title=strrep(title,'مقارنة الشحن السلكي · ','الشحن السلكي  ·  ');
    block=grid(tiles,{'1x',38},{'1x'},paper,[4 4 9 4]);
    place(block,ceil(k/3),3-mod(k-1,3));
    buttons{k}=cmd(block,title,@(~,~)open(k),card,white,13);
    buttons{k}.Tooltip=names{k};
    cmd(block,sprintf('%02d',k),@(~,~)open(k),paper,mint,14);
end
paths=layer(deck,night);paths.Visible='off';deck.RowHeight={'1x'};deck.ColumnWidth={'1x'};
options=grid(paths,{'1x','1x'},{'1x'},night,[0 16 0 16]);
general=choice('02   /   MODELING','دراسة هندسية عامة',...
    {'عرّف متغيرات القرار والثوابت ومقاييس الأداء.',...
     'اختر معادلات مباشرة أو محاكاة أو حالات وانتقالات.',...
     'راجع الصياغة ثم افتح الدراسة للتجارب والتحليل.'},'إنشاء دراسة عامة','course');
linear=choice('01   /   LINEAR PROGRAMMING','برمجة خطية بمتغيّرين',...
    {'أدخل أوقاتًا أو كميات مستمرة وحدود الموارد.',...
     'حدّد الهدف والقيود واحسب النقاط الركنية وقيمها.',...
     'اختبر خطة مقترحة ثم غيّر حدود الموارد وقارن.'},'إنشاء مسألة خطية','linear');
txt(outer,'جامعة الملك عبدالعزيز     •     الهندسة الكهربائية وهندسة الحاسبات     •     EE703',12,soft,'center');
g=struct('panel',pane,'resume',again,'new',create,'linear',linear,'general',general,...
    'cards',{buttons},'start',@newScreen,'home',@homeScreen,'choices',paths);
    function c=choice(code,name,steps,action,kind)
        p=grid(options,{'1x'},{26,43,'1x','1x','1x',48},paper,[20 20 20 20]);
        txt(p,code,13,mint,'right');txt(p,name,21,white,'right');
        for n=1:3
            item=txt(p,steps{n},15,soft,'right');item.WordWrap='on';
        end
        c=cmd(p,action,@(~,~)begin(kind),mint,night,16);
    end
    function newScreen(varargin)
        cards.Visible='off';paths.Visible='on';create.Text='العودة للنماذج';create.ButtonPushedFcn=@homeScreen;
        headline.Text='ما نوع المسألة التي تريد حلها؟';
        sub.Text='اختر المسار المناسب. ستبدأ ببياناتك وتنتقل بين الخطوات حتى مراجعة النتيجة.';
        section.Text='اختر مسار الدراسة';count.Text='02    /    PATHS';
    end
    function homeScreen(varargin)
        paths.Visible='off';cards.Visible='on';create.Text='إنشاء جديد';create.ButtonPushedFcn=@newScreen;
        headline.Text='من النموذج إلى القرار';
        sub.Text='ابدأ بمسألتك أو افتح أحد النماذج أدناه لتعدّل بياناته وتختبر قرارك.';
        section.Text='استكشف النماذج الجاهزة';count.Text=sprintf('%02d    /    MODELS',numel(names));
    end
    function guide(~,~)
        uialert(ancestor(pane,'figure'),strjoin({'١   عرّف القرار والمتغيرات والوحدات والحدود.',...
            '٢   اكتب العلاقة الرياضية واختر إن كانت المحاكاة ضرورية.',...
            '٣   اختبر حالة يمكن التحقق منها يدويًا.',...
            '٤   قارن البدائل مع تثبيت بقية الفرضيات.',...
            '٥   راجع المقاييس والرسوم ودرجة عدم اليقين.',...
            '٦   حدّد هدفك والقيود وابحث عن قرار مستوفٍ.',...
            '٧   افحص النتيجة وغيّر أحد الحدود للتحقق من حساسيتها.'},newline),...
            'دليل مراحل المقرر','Icon','info');
    end
end
function h=layer(parent,bg)
h=uipanel(parent,'BorderType','none','BackgroundColor',bg);
h.Layout.Row=1;h.Layout.Column=1;
end
function p=grid(parent,cols,rows,bg,pad)
p=uigridlayout(parent,[numel(rows) numel(cols)],'ColumnWidth',cols,'RowHeight',rows,...
    'Padding',pad,'ColumnSpacing',10,'RowSpacing',8,'BackgroundColor',bg);
end
function h=place(h,row,col)
h.Layout.Row=row;h.Layout.Column=col;
end
function h=txt(p,t,sz,c,align)
h=uilabel(p,'Text',t,'FontSize',sz,'FontWeight','bold','FontColor',c,'Interpreter','none','HorizontalAlignment',align);
end
function h=cmd(p,t,cb,bg,fg,sz)
h=uibutton(p,'Text',t,'ButtonPushedFcn',cb,'BackgroundColor',bg,'FontColor',fg,'FontSize',sz,'FontWeight','bold');
end
%%@EDL:+edl/interpret.m
function [lines,prompt]=interpret(o)
%% Explain computed results offline. Only aggregate numbers and fixed labels can
%% enter the optional prompt. Never forward the report, formulas or user prose.
m=o.model; keys=fieldnames(m.metrics);
focus=m.stopping.metric;
if any(strcmp(keys,m.objective)),focus=m.objective;end
if any(strcmp(keys,m.objective2)),focus=m.objective2;end
label=identifier(focus,find(strcmp(keys,focus),1));
maintenance=isfield(m.variables,'k')&&isfield(m.states,'down')&&isfield(m.metrics,'availability')&&...
    all(isfield(m.constants,{'D','life','repair'}));
direction='تصغير';if strcmp(m.sense,'max'),direction='تعظيم';end
horizon='نافذة القياس';
if strcmp(m.horizon,'steady'),horizon='الاستقرار طويل الأجل';
elseif ~isempty(m.matrix),horizon=sprintf('نهاية الخطوة %d',m.steps);
elseif ~isempty(m.events),horizon=sprintf('نافذة مدتها %g بعد إحماء %g',m.duration,m.warmup);
elseif isempty(fieldnames(m.random)),horizon='الحساب المباشر';end

switch o.action
    case {'optimize','evaluate','trace'}
        r=o.result;
        if ~o.feasible
            verdict='لم يجتز القرار جميع القيود. استخدم الأرقام لتشخيص السبب فقط.';
        elseif ~strcmp(o.action,'optimize')
            verdict='اجتاز القرار الثابت القيود المطبقة. لم تجر مقارنة ببدائل أخرى.';
        elseif o.certified
            verdict='هذا القرار أمثل ضمن حدود النموذج ودقة الحساب.';
        else
            verdict='اجتاز المرشح القيود، ولم تثبت أمثليته الشاملة. قارن النتائج مع ميزانية بحث أكبر.';
        end
        lines={verdict,decision(r.x),sprintf('أفق القرار هو %s. اتجاه التحسين هو %s. القيمة المحسوبة لدالة الهدف عند هذا القرار هي %.9g.',horizon,direction,r.objective)};
        if maintenance
            lines{2}=sprintf('عدد الفنيين (k) يساوي %g لخدمة %g أجهزة. متوسط التشغيل %g ومتوسط الإصلاح %g بوحدة زمن النموذج.',...
                r.x.k,m.constants.D,m.constants.life,m.constants.repair);
        end
        if o.feasible&&strcmp(o.action,'optimize')
            lines{end+1}='اجتاز القرار القيود المعتمدة. قيمة الدالة المحسوبة ليست حدًا مطلوبًا.';
        end
        lines{end+1}=['مؤشرات القرار  ' values(r.metrics)];
        if isfield(o,'corners')
            %% Only numerical, verified results are sent. Never include labels or the user's question.
            shape=o.corners;
            lines{end+1}=sprintf('عدد الرؤوس المستوفية للقيود الأصلية %d.',size(shape.vertices,1));
            if ~isempty(shape.planFeasible)
                state={'غير مستوفية','مستوفية'};
                lines{end+1}=sprintf('الخطة المقترحة (%.8g, %.8g) قيمتها %.8g وهي %s للقيود الأصلية.',...
                    m.labStudy.plan(1),m.labStudy.plan(2),shape.planScore,state{1+shape.planFeasible});
            end
            alt=shape.alternate;
            if ~isempty(alt)&&alt.feasible&&alt.bounded
                lines{end+1}=sprintf('مع الحدود البديلة يكون الحل (%.8g, %.8g) بقيمة %.8g. التغير عن القيمة المثلى الأصلية %+.8g.',...
                    alt.bestPoint(1),alt.bestPoint(2),alt.bestScore,shape.delta);
                if ~isempty(alt.planFeasible)
                    lines{end+1}=['الخطة المقترحة ' state{1+alt.planFeasible} ' للحدود البديلة.'];
                end
            end
        end
        if ~isempty(r.secondary)
            sign=1;bound='الأدنى';
            if strcmp(m.sense2,'min'),sign=-1;bound='الأعلى';end
            gap=sign*(r.secondary-m.threshold);
            if abs(gap)<=32*eps(max([1 abs(r.secondary) abs(m.threshold)])),gap=0;end
            if strcmp(m.objective2,'availability') && r.secondary>=0 && r.secondary<=1
                lines{end+1}=sprintf('التوافر %.6g%% والحد %s %.6g%%. هامش تحقيق الشرط %+.6g نقطة مئوية.',...
                    100*r.secondary,bound,100*m.threshold,100*gap);
            else
                lines{end+1}=sprintf('قيمة المؤشر الثاني %.8g والحد %s %.8g. هامش تحقيق الشرط %+.6g.',...
                    r.secondary,bound,m.threshold,gap);
            end
            if gap==0
                lines{end+1}='النتيجة على الحد ضمن دقة الحساب. اختبر حساسيتها لتغير المدخلات.';
            elseif gap<0
                lines{end+1}='الهامش السالب يعني أن المؤشر لم يحقق الشرط المطلوب.';
            end
        end
        if ~isempty(fieldnames(r.probability))
            p=r.probability;
            lines{end+1}=sprintf('نجح %d من %d تكرارًا. قارن الحد الأدنى للثقة %.5g%% باحتمال النجاح المطلوب %.5g%%.',...
                p.hits,p.n,p.lower*100,p.required*100);
        end
        if strcmp(m.horizon,'window') && isfield(r.run.exact,focus) && r.run.n>1
            lines{end+1}='قيمة مؤشر القرار تحليلية. يوضح فاصل الثقة تباين تقدير المتوسط بالمحاكاة.';
        end
        if r.run.n>1
            ci=r.intervals.(focus);
            lines{end+1}=sprintf('محاكاة القياس (%d تكرارًا) لمؤشر %s أعطت متوسطًا %.7g وفاصل ثقة %.5g%% من %.7g إلى %.7g.',...
                r.run.n,label,ci(1),100*m.confidence,ci(2),ci(3));
            if strcmp(m.horizon,'window')
                lines{end+1}='فاصل الثقة يصف دقة التقدير ضمن نافذة القياس فقط. لا يُستدل به على الاستقرار.';
            end
            if strcmp(m.horizon,'steady')
                lines{end+1}='يخص الفاصل نافذة المحاكاة فقط. حُسب قرار الاستقرار تحليليًا.';
            elseif ~r.analytic&&~isempty(r.supported)&&~r.supported
                lines{end+1}='فاصل متوسط المؤشر الثاني لا يقع بالكامل في الجانب المطلوب من الحد.';
            end
            if ci(2)==ci(3),lines{end+1}='ثبات العينة لا يستبعد أحداثًا نادرة.';end
        end
    case 'compare'
        rows=o.rows;n=numel(rows);ref=rows(1).intervals.(focus);
        lines={sprintf('متوسط %s في الصف المرجعي %.7g. المقارنة تخص القياس ولا تختبر قيود الأمثلية.',label,ref(1))};
        if n==1
            lines{end+1}='أضف صفًا ثانيًا لقياس الفرق عن المرجع.';
        else
            lines{end+1}=sprintf('نطرح المرجع من كل بديل. فواصل الفروق مصححة للمقارنات المتعددة عند ثقة اسمية %.5g%%.',100*m.confidence);
            for j=2:min(n,6)
                d=rows(j).adjusted.(focus);
                effect='الفاصل يشمل الصفر';if d(2)>0,effect='ارتفاع';elseif d(3)<0,effect='انخفاض';end
                lines{end+1}=sprintf('الصف %d  |  الفرق %+.6g، من %.6g إلى %.6g (%s).',j,d(1),d(2),d(3),effect);
            end
            if n>6,lines{end+1}=sprintf('عُرض أول خمسة بدائل من %d. راجع التقرير للبقية.',n-1);end
        end
    case 'sweep'
        rows=o.rows;n=numel(rows);ok=[rows.feasible];
        parameter='المعامل المختار';
        if any(strcmp(o.key,{'threshold','repair','life','D'})),parameter=o.key;end
        lines={sprintf('مع تغير %s في أفق %s، اجتاز القرار القيود في %d من %d نقاط.',parameter,horizon,nnz(ok),n)};
        valid=find(ok);
        if isempty(valid)
            lines{end+1}='لم يجتز أي مرشح القيود في النقاط المختبرة. راجع القيود ومجال البحث.';
        else
            lines{end+1}=sprintf('ثبتت الأمثلية في %d من النقاط المستوفية.',nnz(ok & [rows.certified]));
            selected=unique(round(linspace(1,numel(valid),min(5,numel(valid)))));
            for j=reshape(valid(selected),1,[])
                lines{end+1}=sprintf('عند %.8g  |  %s  |  الهدف %.8g، %s = %.8g',rows(j).input,...
                    decision(rows(j).x),rows(j).objective,label,rows(j).metrics.(focus));
            end
            lines{end+1}='هذه أمثلة من النقاط المختبرة. قرّب المسافات حول تغير القرار لتحديد الحد بدقة أكبر.';
        end
    case 'noise'
        rows=o.rows;ok=[rows.feasible];
        lines={sprintf('اجتاز %d من %d عمليات بحث وتحقق القيود وفق أفق %s.',nnz(ok),numel(rows),horizon)};
        if any(ok)
            v=[rows(ok).confirmation];gap=abs(v-[rows(ok).search]);
            lines{end+1}=sprintf('بين النتائج المستوفية تراوح هدف التحقق من %.8g إلى %.8g، وأكبر فرق مطلق عن البحث %.6g.',min(v),max(v),max(gap));
            if all([rows(ok).analytic])
                lines{end+1}='التقييم تحليلي. قد تتأثر طريقة البحث بميزانيتها حتى مع ثبات قيمة القرار نفسه.';
            else
                lines{end+1}='اختبر ثبات القرار بزيادة عينة البحث وتغيير البذرة قبل اعتماده.';
            end
        else
            lines{end+1}='لا توجد نتيجة مستوفية للمقارنة. راجع حدود القرار وقيوده.';
        end
    otherwise
        error('EDL:Interpret','No completed study to explain.');
end
lines=lines(:);
if isfield(o,'traceSelected')&&o.traceSelected
    lines=[{'يعرض الرسم مسارًا واحدًا للمحاكاة. أما المؤشرات أدناه فتلخّص الدراسة كاملة.'};lines];
end
instructions=['اكتب فقرة عربية موجزة بلغة سليمة، دون خلط اللغات أو تكرار المطلوب. التزم بحكم MATLAB على استيفاء القيود والأمثلية. ' ...
    'قيمة دالة الهدف هي ناتج الحساب. لا تتعامل معها كشرط إضافي. ' ...
    'بيّن أثر النتيجة وحدود الاستدلال وخطوة تحقق مفيدة. لا تفترض وحدات أو أسبابًا، ولا توصِ بمرشح غير مستوفٍ. ' ...
    'ميّز بين فاصل المحاكاة والاستقرار وبين اجتياز القيود وإثبات الأمثلية.'];
prompt=strjoin([{instructions};lines],newline);
assert(numel(prompt)<=4800,'Summary exceeds the sharing limit.');
end

function s=decision(x)
if isempty(fieldnames(x)),s='لا توجد متغيرات قرار';else,s=['القرار  ' values(x)];end
end

function s=values(x)
keys=fieldnames(x);parts=cell(1,min(5,numel(keys)));
for i=1:numel(parts)
    k=keys{i};parts{i}=sprintf('%s = %.8g',identifier(k,i),x.(k));
end
if numel(keys)>numel(parts),parts{end+1}='…';end
s=strjoin(parts,'، ');
end

function s=identifier(k,i)
%% Use neutral indices for custom identifiers. Never copy a model label into a request.
known={'k','panels','capacity','x','y','profile','modules','rental','stock','R',...
    'availability','queue','margin','risk','acceptance','uptime','cost','charge_min',...
    'adapter_w','initial_v','freeHours','surplus','loss','upA','upB','series','parallel','unavailable','voltage'};
if any(strcmp(k,known)),s=k;else,s=sprintf('#%d',i);end
end
%%@EDL:+edl/interval.m
function [ci,sd,h]=interval(v,confidence)
%% Independent replication mean. Student-t is approximate for non-normal data.
validateattributes(v,{'numeric','logical'},{'vector','nonempty','real','finite'});
validateattributes(confidence,{'numeric'},{'scalar','real','finite','>',0,'<',1});
v=double(v(:)); n=numel(v);
if all(v==v(1))
    %% Summing repeated decimal values can create a spurious sample variance.
    ci=repmat(v(1),1,3); sd=0; h=0; return
end
%% Scale and recenter to retain precision for a large common offset.
[~,exponent]=log2(max(abs(v))); scale=pow2(exponent-1);
v=v/scale;
mu=mean(v); d=v-mu; shift=mean(d);
mu=scale*(mu+shift); sd=scale*(norm(d-shift)/sqrt(n-1));
t=betaincinv(1-double(confidence),(n-1)/2,.5);
h=sd*sqrt((n-1)*(1-t)/t/n);
ci=[mu,mu-h,mu+h];
if any(~isfinite(ci)), error('EDL:Interval','Nonfinite interval. Rescale the observations.'); end
end
%%@EDL:+edl/model.m
function m=model(src)
%% Load a numbered example, JSON file, JSON text or an in-memory model.
if nargin==0, src=1; end
if isnumeric(src)
    integer(src,1,flintmax);
    folder=fullfile(fileparts(fileparts(mfilename('fullpath'))),'models');
    f=dir(fullfile(folder,sprintf('%02d_*.json',src)));
    assert(numel(f)==1,'Unknown model number.');
    src=fullfile(folder,f(1).name);
end
if ischar(src)||isstring(src)
    src=strtrim(textValue(src));
    bom=native2unicode(uint8([239 187 191]),'UTF-8');
    if startsWith(src,bom),src=strtrim(src(numel(bom)+1:end));end
    if ~startsWith(src,'{')
        fid=fopen(src,'rb'); assert(fid>=0,'Model file not found.');
        c=onCleanup(@()fclose(fid));
        bytes=fread(fid,Inf,'*uint8')';
        if numel(bytes)>=3 && isequal(bytes(1:3),uint8([239 187 191])),bytes=bytes(4:end);end
        src=native2unicode(bytes,'UTF-8');
    end
    src=jsondecode(src);
end
assert(isstruct(src)&&isscalar(src),'Expected a single model object.');
if isfield(src,'model'), src=src.model; end
m=defaults(src,struct('title','Custom study','description','','domain','','assumptions','',...
    'units','','laws','','validation','','notes','','constants',struct(),'variables',struct(),...
    'states',struct(),'random',struct(),'matrix',[],'events',[],'initial',0,'steps',24,...
    'duration',24,'warmup',0,'seed',703,'runs',2000,'confidence',.95,'precision',.005,...
    'paired',false,'baseline',struct(),'objective','','sense','min','objective2','','sense2','max',...
    'threshold',[],'constraints',{{}},'references',struct(),'scenarios',[],...
    'search',struct(),'stopping',struct(),'horizon','window','chance',struct()));
assert(islogical(m.paired)&&isscalar(m.paired),'paired must be true or false.');
for field={'constants','variables','states','random','baseline','references','metrics'}
    k=field{1};
    assert(isfield(m,k)&&isstruct(m.(k))&&isscalar(m.(k)),['Expected one object under ' k '.']);
end
assert(~isempty(fieldnames(m.metrics)),...
    'Define at least one output under metrics.');
if isfield(m,'callback')
    assert(isa(m.callback,'function_handle') && isempty(m.events) && isempty(m.matrix),...
        'External model requires a trusted MATLAB function handle supplied in memory. Reattach it before running.');
end
names=fieldnames(m.metrics);
if isstring(m.objective),m.objective=textValue(m.objective);end
if isempty(m.objective),m.objective=names{1};end
if ~isempty(m.events) && isempty(fieldnames(m.states)),error('EDL:States','Define event states.');end
if isempty(m.events) && ~isempty(fieldnames(m.states)),error('EDL:States','State variables require events.');end
if isnumeric(m.objective),m.objective=num2str(scalar(m.objective),17);end
if isempty(m.objective2),m.objective2='';end
if ~isempty(m.threshold),m.threshold=scalar(m.threshold);end
for field={'title','domain','description','laws','units','assumptions','notes','validation',...
        'objective','objective2','sense','sense2','horizon'}
    m.(field{1})=textValue(m.(field{1}));
end
for field=fieldnames(m.references)'
    m.references.(field{1})=scalar(m.references.(field{1}));assert(isfield(m.metrics,field{1}),'Unknown reference metric.');
end
if isempty(m.constraints),m.constraints={};end
if ischar(m.constraints)||isstring(m.constraints),m.constraints=cellstr(m.constraints);end
assert(iscell(m.constraints)&&(isempty(m.constraints)||isvector(m.constraints)),'Expected constraint expressions.');
for j=1:numel(m.constraints),m.constraints{j}=textValue(m.constraints{j});end
%% Integer arithmetic saturates before modular seed offsets and fractional calculations.
for k={'seed','runs','initial','steps','duration','warmup','confidence','precision'}
    m.(k{1})=scalar(m.(k{1}));
end
m.search=defaults(m.search,struct('method','auto','budget',240,'runs',min(500,m.runs),'tolerance',1e-7));
m.stopping=defaults(m.stopping,struct('mode','fixed','metric',names{1},'batch',min(m.runs,500),...
    'maxRuns',max(10000,m.runs),'range',[]));
m.chance=defaults(m.chance,struct('metric','','cutoff',0,'sense','max','required',.8));
m.search.method=lower(textValue(m.search.method));
assert(any(strcmp(m.search.method,{'auto','enumerate','linear','de','hybrid'})),'Unknown search method.');
m.stopping.mode=textValue(m.stopping.mode); m.stopping.metric=textValue(m.stopping.metric);
m.chance.metric=textValue(m.chance.metric); m.chance.sense=textValue(m.chance.sense);
integer(m.seed,0,2^32-1); integer(m.runs,30,1000000); integer(m.steps,1,100000);
m.search.budget=integer(m.search.budget,1,1000000); m.search.runs=integer(m.search.runs,30,1000000);
m.search.tolerance=scalar(m.search.tolerance); assert(m.search.tolerance>=0&&m.search.tolerance<.1,'Invalid tolerance.');
assert(m.duration>0 && m.warmup>=0 && isfinite(m.duration+m.warmup) && ...
    m.duration+m.warmup>m.warmup && m.precision>0,...
    'Use positive duration and precision, nonnegative warm-up.');
assert(m.confidence>.5&&m.confidence<1-1e-10,'Check confidence level.');
assert(any(strcmp(m.sense,{'min','max'}))&&any(strcmp(m.sense2,{'min','max'})),'Use min or max.');
assert(any(strcmp(m.horizon,{'window','steady'})),'Unknown decision horizon.');
assert(isfield(m.metrics,m.stopping.metric)&&any(strcmp(m.stopping.mode,{'fixed','sequential'})),...
    'Check stopping metric and mode.');
m.stopping.batch=integer(m.stopping.batch,30,1000000);m.stopping.maxRuns=integer(m.stopping.maxRuns,30,1000000);
if strcmp(m.stopping.mode,'sequential')
    assert(m.stopping.maxRuns>=m.stopping.batch && ceil(m.stopping.maxRuns/m.stopping.batch)<=1000,...
        'Use 1 to 1000 planned looks.');
end
b=m.stopping.range;
assert(isempty(b)||(isnumeric(b)&&isreal(b)&&isvector(b)&&numel(b)==2&&all(isfinite(b))&&b(2)>b(1)),...
    'Invalid stopping range.');
if ~isempty(b),m.stopping.range=double(b);end
if ~isempty(m.objective2)
    scalar(m.threshold);
    code=edl.expr(m.objective2);
    assert(~any(strcmp(code.tokens{end},{'<','>','<=','>=','==','!='})),'Enter second output without an outer comparison.');
end
if ~isempty(m.chance.metric)
    m.chance.cutoff=scalar(m.chance.cutoff);m.chance.required=scalar(m.chance.required);
    assert(isfield(m.metrics,m.chance.metric)&&m.chance.required>0&&m.chance.required<=1&&...
        any(strcmp(m.chance.sense,{'max','min'}))&&strcmp(m.horizon,'window'),...
        'Chance constraint needs a valid metric, direction, probability and finite window.');
end
%% Metrics see model inputs and the current state. Decisions see metric means.
inputs=[fieldnames(m.variables);fieldnames(m.constants)];
observed=[inputs;fieldnames(m.states);fieldnames(m.random)];
if ~isempty(m.matrix),observed{end+1,1}='state';end
outputs=[inputs;names];
allNames={};
for key={'variables','constants','states','random','metrics'}
    obj=m.(key{1});
    fn=fieldnames(obj);
    for j=1:numel(fn)
        k=fn{j};
        assert(isvarname(k)&&~any(strcmp(k,{'neg','pos','state','where','min','max','sqrt','exp','sin','cos','log','abs','round','floor','ceil'})),...
            'Use distinct valid MATLAB names without reserved functions or state.');
        v=obj.(k);
        switch key{1}
            case 'variables'
                assert(iscell(v)&&isvector(v)&&numel(v)==3,'Use [lower,upper,"int" or "real"].');
                v{1}=scalar(v{1}); v{2}=scalar(v{2}); v{3}=textValue(v{3});
                assert(v{1}<=v{2}&&isfinite(v{2}-v{1})&&any(strcmp(v{3},{'int','real'})),'Decision type or bounds invalid.');
                if strcmp(v{3},'int'), integer(v{1},-flintmax,flintmax);integer(v{2},-flintmax,flintmax);end
                if ~isfield(m.baseline,k),m.baseline.(k)=v{1};end
                m.variables.(k)=v;
            case 'constants',m.constants.(k)=scalar(v);
            case 'random'
                m.random.(k)=distribution(v);
            case 'states'
                assert(isnumeric(v)&&isreal(v)&&isvector(v)&&numel(v)==2&&all(isfinite(v))&&v(1)>=0&&v(1)<=v(2),...
                    'State must be [initial, upper].');
                m.states.(k)=double(v);
            case 'metrics'
                if isfield(m,'callback'),checkExpr(v);else,checkExpr(v,observed);end
        end
    end
    allNames=[allNames;fn(:)];
end
assert(numel(unique(allNames))==numel(allNames),'Duplicate variable, constant, random input, state or output.');
assert(isempty(m.matrix)||isempty(m.events),'Choose events OR a transition matrix.');
assert(isempty(m.matrix)||isempty(fieldnames(m.random)),'Use fixed or decision-dependent transition probabilities.');
if ~isempty(m.matrix)
    m.matrix=transitionRows(m.matrix,inputs);
    integer(m.initial,0,size(m.matrix,1)-1);
end
if ~isempty(m.events)
    assert(isvector(m.events)&&numel(m.events)<=100&&numel(fieldnames(m.states))<=100,...
        'Use at most 100 events and 100 states.');
    events=struct('name',{},'clock',{},'value',{},'enabled',{},'shape',{},'set',{});
    for i=1:numel(m.events)
        if iscell(m.events),e=m.events{i};else,e=m.events(i);end
        e=defaults(e,struct('enabled','1','shape',1,'set',struct()));
        e.name=textValue(e.name); e.clock=textValue(e.clock); e.shape=scalar(e.shape);
        checkExpr(e.enabled,observed);checkExpr(e.value,observed);
        assert(~isempty(strtrim(e.name))&&any(strcmp(e.clock,{'rate','fixed','weibull'}))&&...
            (~strcmp(e.clock,'weibull')||e.shape>0),'Invalid event clock, name or shape.');
        assert(isstruct(e.set)&&isscalar(e.set),'Use a single object for an event update.');
        kk=fieldnames(e.set);
        for j=1:numel(kk),assert(isfield(m.states,kk{j}),'Unknown state in event update.');checkExpr(e.set.(kk{j}),observed);end
        events(i)=struct('name',e.name,'clock',e.clock,'value',e.value,'enabled',e.enabled,'shape',e.shape,'set',e.set);
    end
    assert(numel(unique({events.name}))==numel(events),'Event names must be distinct.');
    m.events=events;
end
checkExpr(m.objective,outputs);
g=edl.residuals(m);
for j=1:numel(g),checkExpr(g{j},outputs);end
m.baseline=edl.checkX(m,m.baseline);
end

function a=defaults(a,b)
assert(isstruct(a)&&isscalar(a),'Expected a JSON object.');
fn=fieldnames(b);
for j=1:numel(fn),if ~isfield(a,fn{j}),a.(fn{j})=b.(fn{j});end,end
end
function x=scalar(x)
assert(isnumeric(x)&&isreal(x)&&isscalar(x)&&isfinite(x),'Expected one finite numeric value.');
x=double(x);
end
function x=integer(x,l,h)
x=scalar(x);assert(fix(x)==x&&x>=l&&x<=h,'Integer value outside allowed range.');
end
function s=textValue(s)
if isstring(s)&&isscalar(s)&&~ismissing(s),s=char(s);end
assert(ischar(s)&&(isrow(s)||isempty(s)),'Expected one text value.');
end
function checkExpr(v,allowed)
if isnumeric(v),v=scalar(v);else,v=textValue(v);end
code=edl.expr(v);
if nargin==1,return;end
refs=code.tokens(code.arity==0 & isnan(code.num));
for i=1:numel(refs)
    if ~any(strcmp(refs{i},allowed))
        error('EDL:Name','Unknown symbol "%s" in %s',refs{i},code.source);
    end
end
end
function v=distribution(v)
assert(iscell(v)&&isvector(v)&&any(numel(v)==[2 3]),'Check distribution specification.');
v{1}=lower(textValue(v{1}));
if numel(v)==2 && strcmp(v{1},'exp'),v{3}=0;end
assert(numel(v)==3,'Specify both distribution parameters.');
v{2}=scalar(v{2}); v{3}=scalar(v{3});
switch v{1}
    case 'normal',valid=v{3}>0;
    case 'uniform',valid=v{2}<v{3}&&isfinite(v{3}-v{2});
    case 'weibull',valid=v{2}>0&&v{3}>0;
    case 'exp',valid=v{2}>0&&v{3}==0;
    otherwise,error('EDL:Distribution','Unknown distribution %s.',v{1});
end
assert(valid,['Invalid parameters for ' v{1} '.']);
end
function M=transitionRows(M,inputs)
%% Mixed JSON matrices can decode as a column of numeric or cell rows.
if iscell(M)&&isvector(M)&&all(cellfun(@(r)iscell(r)||(isnumeric(r)&&~isscalar(r)),M))
    n=numel(M); assert(n<=256,'At most 256 Markov states.');
    rows=cell(n,n);
    for j=1:n
        r=M{j}; assert(isvector(r)&&numel(r)==n,'Expected a square transition matrix.');
        if isnumeric(r),r=num2cell(r);end
        rows(j,:)=reshape(r,1,n);
    end
    M=rows;
end
assert(ismatrix(M)&&size(M,1)==size(M,2)&&size(M,1)<=256,'Expected a square transition matrix of at most 256 states.');
if iscell(M)
    for j=1:numel(M),checkExpr(M{j},inputs);end
else
    assert(isnumeric(M)&&isreal(M),'Use numeric probabilities or expressions.');
    M=double(M);
    assert(all(isfinite(M(:)))&&all(M(:)>=0)&&all(abs(sum(M,2)-1)<=1e-10),...
        'Transition probabilities must be nonnegative and each row must sum to one.');
end
end
%%@EDL:+edl/newStudy.m
function [w,api]=newStudy(onAccept,show,saved)
%% إنشاء دراسة خطية بمتغيرين مستمرين. تبقى مسودة الدراسة مستقلة حتى اعتمادها.
if nargin<1,onAccept=[];end
if nargin<2,show=true;end
ink=[.07 .18 .26];teal=[.015 .43 .39];pale=[.94 .97 .975];white=[1 1 1];
w=uifigure('Name','EE703   |   دراسة خطية جديدة','Position',[70 60 930 610],...
    'Color',pale,'Visible','off','AutoResizeChildren','off','Scrollable','on');
canvas=uipanel(w,'BorderType','none','BackgroundColor',pale);
resize([],[]);w.SizeChangedFcn=@resize;
root=uigridlayout(canvas,[5 1],'RowHeight',{46,34,'1x',36,40},...
    'RowSpacing',7,'Padding',[14 12 14 12],'BackgroundColor',pale);
head=uigridlayout(root,[1 2],'ColumnWidth',{160,'1x'},'BackgroundColor',ink,'Padding',[12 3 12 3]);
badge=label(head,'EE703   /   LP',15,[.6 .92 .87]);badge.HorizontalAlignment='left';
heading=label(head,'',18,white);
steps={'المسألة','المتغيرات','الهدف','القيود','الحل','التحقق','النتائج'};
nav=uigridlayout(root,[1 7],'Padding',[0 0 0 0],'ColumnSpacing',4,'BackgroundColor',pale);
marks=cell(1,7);
for k=7:-1:1
    marks{k}=label(nav,sprintf('%d   %s',k,steps{k}),14,ink);
    marks{k}.HorizontalAlignment='center';
end
body=uigridlayout(root,[1 1],'Padding',[0 0 0 0],'BackgroundColor',white);
status=label(root,'',13,ink);
bar=uigridlayout(root,[1 4],'ColumnWidth',{222,'1x',133,105},...
    'Padding',[0 0 0 0],'BackgroundColor',pale);
forward=button(bar,'التالي',@next,teal);
progress=label(bar,'',13,ink);
prev=button(bar,'السابق',@back,ink);
button(bar,'إغلاق',@(~,~)delete(w),ink);
pages=cell(1,7);step=1;
%% تعريف المسألة وحدود الدراسة.
g=page(1,{30,24,36,24,'1x',24,36,24,36});
label(g,'ما القرار الذي تريد اتخاذه؟ صِف ما يمكن تغييره وما يقيّد اختيارك.',16,teal);
label(g,'عنوان الدراسة',14,ink);
titleBox=field(g,'دراسة خطية جديدة');
label(g,'وصف المسألة والقرار المطلوب',14,ink);
description=uitextarea(g,'Value',{''},'FontSize',15);
label(g,'وحدات الكمية والهدف والموارد',14,ink);
units=field(g,'');
label(g,'افتراضات النموذج',14,ink);
assumptions=field(g,'يمكن تجزئة الكميات. معاملات الهدف والقيود ثابتة.');
%% الأسماء وصفية بينما تظل الرموز الرياضية مستقرة.
g=page(2,{36,40,'1x',50});
label(g,'عرّف الكميتين اللتين يحددهما الحل.',17,teal);
label(g,'الصف الأول للمتغير x والثاني للمتغير y. اكتب الاسم بالعربية أو الإنجليزية.',15,ink);
names=uitable(g,'Data',{'x','0','';'y','0',''},'ColumnName',{'اسم المتغير','الحد الأدنى','الحد الأعلى'},...
    'ColumnFormat',{'char','char','char'},'ColumnEditable',true(1,3),...
    'ColumnWidth',{330,180,180},'FontSize',15);
label(g,'اترك الحد الأعلى فارغًا إذا لم يرد في المسألة. يمكن أن تحدد القيود أقصى كمية ممكنة لكل متغير.',14,ink);
%% دالة الهدف.
g=page(3,{38,32,42,36,42,62,'1x'});
label(g,'اختر اتجاه التحسين وأدخل مساهمة الوحدة الواحدة من كل متغير.',16,teal);
label(g,'الاتجاه',14,ink);
sense=uidropdown(g,'Items',{'تعظيم   Maximize','تقليل   Minimize'},...
    'ItemsData',{'max','min'},'Value','max','FontSize',15,'ValueChangedFcn',@formula);
row=split(g,{'1x','1x'});xName=label(row,'x',15,ink);yName=label(row,'y',15,ink);
row=split(g,{'1x','1x'});coefX=field(row,'');coefY=field(row,'');
coefX.ValueChangedFcn=@formula;coefY.ValueChangedFcn=@formula;
equation=label(g,'',22,teal);equation.HorizontalAlignment='center';
label(g,'لزيادة العائد اختر التعظيم، ولخفض التكلفة اختر التقليل. اكتب صفرًا إذا لم يسهم أحد المتغيرين في الهدف.',14,ink);
%% يعاد استخدام جدول القيود نفسه لتغيير السعات منعًا لاختلاف الصفوف.
g=page(4,{31,34,'1x',36,38});
pages{6}=pages{4};
constraintTitle=label(g,'',15,teal);hint=label(g,'',14,ink);
rows={'','','','<=','','';'','','','<=','',''};
constraints=uitable(g,'Data',rows,'ColumnName',{'اسم القيد','معامل x','معامل y','العلاقة','الحد الأصلي','حد بديل'},...
    'ColumnFormat',{'char','char','char',{'<=','>=','=='},'char','char'},...
    'ColumnEditable',true(1,6),'ColumnWidth',{200,102,102,88,125,125},'FontSize',14);
row=split(g,{136,136,'1x'});
add=button(row,'إضافة قيد',@addRow,teal);drop=button(row,'حذف آخر قيد',@dropRow,ink);
planNote=label(row,'',13,ink);
row=split(g,{55,'1x',55,'1x','2x'});
label(row,'x',15,ink);planX=field(row,'');label(row,'y',15,ink);planY=field(row,'');
label(row,'خطة مقترحة للفحص  •  اختيارية',14,ink);
%% عرض الحل الأساسي قبل الانتقال إلى التحقق والمقارنة.
g=page(5,{32,'1x',28,'1x'});
baseHeadline=label(g,'',16,teal);
baseText=uitextarea(g,'Editable','off','FontSize',14);
label(g,'رؤوس المنطقة الممكنة وقيمة الهدف عند كل رأس',14,ink);
vertices=uitable(g,'Data',zeros(0,3),'ColumnName',{'x','y','Z'},...
    'ColumnWidth',{230,230,230},'FontSize',14);
g=page(7,{38,'1x'});
resultHeadline=label(g,'',16,teal);
results=uitextarea(g,'Editable','off','FontSize',15,'FontColor',ink);
api=struct('title',titleBox,'description',description,'units',units,'assumptions',assumptions,...
    'names',names,'coefX',coefX,'coefY',coefY,'sense',sense,'constraints',constraints,...
    'planX',planX,'planY',planY,'next',@next,'back',@back,'add',@addRow,'drop',@dropRow,...
    'solve',@solve,'accept',@accept,'results',results,'vertices',vertices,'status',status,...
    'forward',forward,'step',@currentStep);
try
    if nargin>=3&&~isempty(saved),restore(saved);end
    visit(1);w.UserData=api;
catch ex
    delete(w);rethrow(ex);
end
if show,w.Visible='on';end

    function resize(~,~)
        pos=w.Position;canvas.Position=[1 1 max(855,pos(3)-2) max(590,pos(4)-2)];
    end
    function g=page(i,heights)
        pages{i}=uipanel(body,'BorderType','none','BackgroundColor',white,...
            'Visible','off');
        pages{i}.Layout.Row=1;pages{i}.Layout.Column=1;
        g=uigridlayout(pages{i},[numel(heights) 1],'RowHeight',heights,...
            'BackgroundColor',white,'RowSpacing',5,'Padding',[18 10 18 10]);
    end
    function i=currentStep()
        i=step;
    end
    function formula(~,~)
        try
            equation.Text=sprintf('%s   Z = %s',sense.Value,linear([number(coefX.Value,'x'),number(coefY.Value,'y')]));
        catch
            equation.Text='Z = c₁ x + c₂ y';
        end
    end
    function addRow(varargin)
        constraints.Data=[constraints.Data;{'','','','<=','',''}];
    end
    function dropRow(varargin)
        d=constraints.Data;
        if ~isempty(d),constraints.Data=d(1:end-1,:);end
    end
    function back(varargin)
        visit(max(1,step-1));
    end
    function next(varargin)
        try
            switch step
                case {1,2,3}
                    readForm(step);
                case 4
                    s=readForm(4);
                    q=analyze(s);
                    baseHeadline.Text=summary(q);
                    baseText.Value=[expressions(s);{''};q.lines(:)];
                    vertices.Data=[q.vertices q.scores(:)];
                case 6
                    solve();return
                case 7
                    accept();return
            end
            visit(step+1);
        catch ex
            problem(ex);
        end
    end
    function problem(ex)
        status.FontColor=[.7 .19 .1];status.Text=ex.message;
        if ~show,rethrow(ex);end
    end
    function visit(i)
        pages{step}.Visible='off';step=i;pages{step}.Visible='on';
        heading.Text=['البرمجة الخطية بمتغيرين    /    ' steps{i}];
        progress.Text=sprintf('الخطوة %d من 7',i);
        for j=1:7
            marks{j}.FontColor=ink;marks{j}.BackgroundColor=pale;
        end
        marks{i}.BackgroundColor=teal;marks{i}.FontColor=white;
        prev.Enable='on';if i==1,prev.Enable='off';end
        forward.Enable='on';forward.Text='التالي';
        status.FontColor=ink;status.Text='يمكنك الرجوع إلى أي خطوة سابقة لتعديل المدخلات.';
        if i==3
            d=names.Data;xName.Text=['x   •   ' d{1,1}];yName.Text=['y   •   ' d{2,1}];formula([],[]);
        elseif i==4||i==6
            d=names.Data;constraintTitle.Text=sprintf('x = %s     |     y = %s',d{1,1},d{2,1});
            if i==4
                hint.Text='أدخل صفًا لكل قيد. اختر العلاقة من القائمة. يمكن إدخال الحد البديل لاحقًا في خطوة التحقق.';
                add.Enable='on';drop.Enable='on';constraints.ColumnEditable=true(1,6);
                planNote.Text='اترك الصف غير المستخدم فارغًا. اكتب صفرًا للمعامل غير المستخدم.';
                forward.Text='حل المسألة الأساسية';
            else
                hint.Text='عدّل عمود الحد البديل فقط لإعادة الحل. يحتفظ كل صف فارغ بحدّه الأصلي.';
                add.Enable='off';drop.Enable='off';constraints.ColumnEditable=[false(1,5) true];
                planNote.Text='لفحص خطة مستقلة أدخل قيمتي المتغيرين أدناه. يمكنك تركهما فارغتين.';
                forward.Text='تحقق واعرض النتائج';
            end
        elseif i==5
            forward.Text='التحقق وتجربة بديل';
        elseif i==7
            forward.Text='فتح الدراسة في المختبر';
            if isempty(onAccept),forward.Enable='off';end
        end
    end
    function [m,r]=solve(varargin)
        s=readForm(6);r=analyze(s);
        [m,reason]=build(s,r);
        resultHeadline.Text=summary(r);
        results.Value=[{s.title};expressions(s);{''};r.lines(:)];
        visit(7);
        if isempty(m)
            forward.Enable='off';status.Text=reason;status.FontColor=[.7 .19 .1];
        else
            status.Text='راجع الحل ثم افتح الدراسة في المختبر لحفظها أو متابعة التحليل.';
        end
    end
    function accept(varargin)
        [m,r]=solve();
        if isempty(m)||isempty(onAccept),return;end
        onAccept(m,r);delete(w);
    end
    function s=readForm(through)
        s.title=strtrim(titleBox.Value);
        assert(~isempty(s.title),'أدخل عنوانًا للدراسة.');
        s.description=strtrim(strjoin(cellstr(description.Value),newline));
        s.units=strtrim(units.Value);s.assumptions=strtrim(assumptions.Value);
        if through==1,return;end
        d=names.Data;s.names=cell(1,2);s.lb=zeros(1,2);s.ub=inf(1,2);
        for j=1:2
            s.names{j}=strtrim(char(d{j,1}));
            assert(~isempty(s.names{j}),'أدخل اسمًا لكل متغير.');
            s.lb(j)=number(d{j,2},['الحد الأدنى للمتغير ' s.names{j}]);
            if ~openUpper(d{j,3})
                s.ub(j)=number(d{j,3},['الحد الأعلى للمتغير ' s.names{j}]);
            end
            assert(s.lb(j)<=s.ub(j),'يجب ألّا يقل الحد الأعلى عن الحد الأدنى.');
        end
        assert(~strcmp(s.names{1},s.names{2}),'استخدم اسمًا مختلفًا لكل متغير.');
        if through==2,return;end
        s.sense=sense.Value;
        s.coef=[number(coefX.Value,'معامل x في الهدف') number(coefY.Value,'معامل y في الهدف')];
        if through==3,return;end
        s.A=zeros(0,2);s.b=zeros(0,1);s.labels={};s.ops={};s.plan=[];s.altB=[];
        d=constraints.Data;alt=[];changed=false;
        for j=1:size(d,1)
            if all(cellfun(@blank,d(j,[1 2 3 5 6]))),continue;end
            n=size(s.A,1)+1;tag=sprintf('القيد %d',j);
            name=strtrim(char(d{j,1}));if isempty(name),name=tag;end
            s.labels{n,1}=name;
            s.A(n,:)=[number(d{j,2},[tag '  •  x']) number(d{j,3},[tag '  •  y'])];
            op=strtrim(char(d{j,4}));if strcmp(op,'='),op='==';end
            assert(any(strcmp(op,{'<=','>=','=='})),'اختر علاقة صحيحة للقيد.');
            s.ops{n,1}=op;s.b(n,1)=number(d{j,5},[tag '  •  الحد الأصلي']);
            alt(n,1)=s.b(n);
            if through>=6&&~blank(d{j,6})
                alt(n)=number(d{j,6},[tag '  •  الحد البديل']);changed=true;
            end
        end
        if changed,s.altB=alt;end
        if through>=6&&(~blank(planX.Value)||~blank(planY.Value))
            s.plan=[number(planX.Value,'الخطة المقترحة x') number(planY.Value,'الخطة المقترحة y')];
        end
    end
    function restore(s)
        titleBox.Value=s.title;description.Value=regexp(s.description,'\r\n|\n|\r','split');
        units.Value=s.units;assumptions.Value=s.assumptions;
        for j=1:2
            upper='';if isfinite(s.ub(j)),upper=fmt(s.ub(j));end
            names.Data(j,:)={s.names{j},fmt(s.lb(j)),upper};
        end
        coefX.Value=fmt(s.coef(1));coefY.Value=fmt(s.coef(2));sense.Value=s.sense;
        d=cell(numel(s.b),6);a=reshape(s.A,numel(s.b),2);
        for j=1:numel(s.b)
            alt='';if ~isempty(s.altB)&&s.altB(j)~=s.b(j),alt=fmt(s.altB(j));end
            d(j,:)={s.labels{j},fmt(a(j,1)),fmt(a(j,2)),s.ops{j},fmt(s.b(j)),alt};
        end
        if ~isempty(s.altB)&&all(cellfun(@blank,d(:,6))),d{1,6}=fmt(s.altB(1));end
        constraints.Data=d;
        if ~isempty(s.plan),planX.Value=fmt(s.plan(1));planY.Value=fmt(s.plan(2));end
    end
end

function r=analyze(s)
r=edl.cornerStudy(s.names,s.coef,s.sense,s.A,s.ops,s.b,s.lb,s.ub,s.plan,s.altB);
end
function [m,reason]=build(s,r)
%% يحتوي نموذج المختبر على صندوق منتهٍ يشمل المنطقة الأصلية والبديلة والخطة المدخلة.
m=[];reason='';hi=s.ub;derived=~isfinite(hi);hi(derived)=s.lb(derived);
if ~r.feasible||~r.bounded,reason='راجع حدود المسألة الأصلية قبل فتحها في المختبر. يمكنك الاطلاع على التحقق أدناه.';return;end
cases={r};if ~isempty(r.alternate),cases{2}=r.alternate;end
for j=1:numel(cases)
    q=cases{j};
    if ~q.feasible,continue;end
    if any(derived)&&~q.regionBounded
        reason='مجال القرارات غير محدود. لنقل الدراسة أدخل حدودًا عليا واقعية في خطوة المتغيرات.';return
    end
    largest=max(q.vertices,[],1);hi(derived)=max(hi(derived),largest(derived));
end
usePlan=~isempty(s.plan)&&all(s.plan>=s.lb)&&all(s.plan<=s.ub);
if usePlan,hi=max(hi,s.plan);end
if any(derived)&&~any(cellfun(@(q)q.feasible,cases))
    reason='لا توجد منطقة ممكنة لاستنتاج الحدود العليا. راجع القيود أو أدخل الحدود في خطوة المتغيرات.';return
end
q=struct();q.title=s.title;q.description=s.description;q.domain='البرمجة الخطية بمتغيرين';
q.units=s.units;q.assumptions=s.assumptions;q.sense=s.sense;q.objective='Z';
q.metrics.Z=linear(s.coef);q.constants=struct();q.constraints=cell(1,numel(s.b));
q.variables.x={s.lb(1),hi(1),'real'};q.variables.y={s.lb(2),hi(2),'real'};
for j=1:numel(s.b)
    key=sprintf('b%d',j);q.constants.(key)=s.b(j);
    q.constraints{j}=[linear(s.A(j,:)) s.ops{j} key];
end
q.laws=sprintf('x = %s   |   y = %s',s.names{:});
for j=1:numel(s.b),q.laws=[q.laws newline sprintf('b%d   %s',j,s.labels{j})];end
if any(derived)
    q.laws=[q.laws newline 'استُنتجت الحدود العليا غير المدخلة من رؤوس الحالات المحددة مع تضمين الخطة عند إدخالها. أعد بناء الدراسة عند تغيير السعات.'];
end
q.validation='تحقّق من القيود عند الرؤوس وقارن قيم الهدف في كل حالة.';
base=s.lb;if r.feasible&&r.bounded,base=r.bestPoint;end
if usePlan,base=s.plan;end
q.baseline=point(base,s.lb,hi);
if numel(cases)==2&&r.feasible&&r.bounded&&r.alternate.feasible&&r.alternate.bounded
    desc={'حل المسألة الأصلية','حل المسألة بالحدود البديلة'};
    for j=1:2
        v=point(cases{j}.bestPoint,s.lb,hi);rhs=s.b;if j==2,rhs=s.altB;end
        for k=1:numel(rhs),v.(sprintf('b%d',k))=rhs(k);end
        q.scenarios(j).name=desc{j};q.scenarios(j).values=v;
    end
end
q.labStudy=s;m=edl.model(q);
end
function v=point(p,lo,hi)
p=max(lo,min(hi,reshape(p,1,2)));v=struct('x',p(1),'y',p(2));
end
function lines=expressions(s)
lines={sprintf('x = %s    |    y = %s',s.names{:});sprintf('%s   Z = %s',s.sense,linear(s.coef))};
for j=1:numel(s.b)
    t=sprintf('%s    %s %s %s',s.labels{j},linear(s.A(j,:)),s.ops{j},fmt(s.b(j)));
    if ~isempty(s.altB)&&s.altB(j)~=s.b(j),t=[t '    ←    ' fmt(s.altB(j))];end
    lines{end+1,1}=t;
end
end
function t=summary(r)
if ~r.feasible,t='لا توجد نقطة تحقق جميع القيود.';
elseif ~r.bounded,t='يمكن تحسين الهدف دون حد.';
else,t=sprintf('x = %.10g     |     y = %.10g     |     Z = %.10g',r.bestPoint(1),r.bestPoint(2),r.bestScore);end
end
function t=linear(c)
t=sprintf('%.17g*x%+.17g*y',c(1),c(2));
end
function t=fmt(v)
t=sprintf('%.17g',v);
end
function yes=blank(v)
yes=isempty(v)||((ischar(v)||isstring(v))&&isempty(strtrim(char(v))));
end
function yes=openUpper(v)
yes=blank(v)||(isnumeric(v)&&isscalar(v)&&v==Inf)||...
    ((ischar(v)||isstring(v))&&any(strcmpi(strtrim(char(v)),{'inf','+inf','∞'})));
end
function v=number(t,name)
%% التعامل مع الأرقام العربية والهندية والفاصل العشري دون تنفيذ أي تعبير نصي.
if isnumeric(t),v=double(t);
else
    t=strtrim(char(t));
    for code=[1632 1776]
        idx=double(t)>=code&double(t)<code+10;t(idx)=char(double(t(idx))-code+48);
    end
    t=strrep(strrep(t,'٫','.'),'−','-');
    if isempty(regexp(t,'^[+-]?(?:[0-9]+\.?[0-9]*|\.[0-9]+)(?:[Ee][+-]?[0-9]+)?$','once'))
        v=NaN;
    else,v=str2double(t);end
end
assert(isscalar(v)&&isreal(v)&&isfinite(v),['أدخل عددًا صالحًا في حقل ' name '.']);
end
function g=split(p,widths)
g=uigridlayout(p,[1 numel(widths)],'ColumnWidth',widths,'Padding',[0 0 0 0],'BackgroundColor',[1 1 1]);
end
function h=label(p,t,sz,c)
h=uilabel(p,'Text',t,'FontSize',sz,'FontColor',c,'Interpreter','none','HorizontalAlignment','right');
end
function h=field(p,t)
h=uieditfield(p,'text','Value',t,'FontSize',15);
end
function h=button(p,t,cb,c)
h=uibutton(p,'Text',t,'ButtonPushedFcn',cb,'BackgroundColor',c,'FontColor',[1 1 1],'FontSize',14);
end
%%@EDL:+edl/noise.m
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
%%@EDL:+edl/optAffine.m
function [affine,rows,planes] = optAffine(m,names)
%% Propagate affine coefficients through the same expression grammar used for scoring.
%% Nonlinear or unsupported operations fall back to a general search.
d=numel(names);
affine=false;
rows=[];
planes=[];
if isfield(m,'callback') || ~isempty(m.chance.metric) || ~isempty(m.matrix) || ~isempty(m.events) || ~isempty(fieldnames(m.random))
    return
end
basis=eye(d+1);
env=struct();
for j=1:d
    env.(names{j})=basis(j,:);
end
cn=fieldnames(m.constants);
for j=1:numel(cn)
    env.(cn{j})=m.constants.(cn{j})*basis(end,:);
end
mn=fieldnames(m.metrics);
for j=1:numel(mn)
    env.(mn{j})=linearRow(m.metrics.(mn{j}),env,basis(end,:));
end
g=edl.residuals(m);
obj=linearRow(m.objective,env,basis(end,:));
if strcmp(m.sense,'max'), obj=-obj; end
affine=~isempty(obj);
for j=1:numel(g)
    q=linearRow(g{j},env,basis(end,:));
    if ~isempty(q)
        planes=[planes; q]; %#ok<AGROW>
    else
        affine=false;
    end
end
if affine, rows=[obj;planes]; end
end

function row=linearRow(form,env,one)
row=[];
code=edl.expr(form);
st=zeros(numel(code.tokens),numel(one));
top=0;
for j=1:numel(code.tokens)
    tok=code.tokens{j};
    v=code.num(j);
    if isfinite(v)
        top=top+1;
        st(top,:)=one*v;
    elseif code.arity(j)==1 && (strcmp(tok,'neg') || strcmp(tok,'pos'))
        if top<1, return; end
        if strcmp(tok,'neg'), st(top,:)=-st(top,:); end
    elseif any(strcmp(tok,{'+','-','*','/'}))
        if top<2, return; end
        a=st(top-1,:);
        b=st(top,:);
        top=top-1;
        switch tok
            case '+'
                z=a+b;
            case '-'
                z=a-b;
            case '*'
                if ~any(a(1:end-1))
                    z=a(end)*b;
                elseif ~any(b(1:end-1))
                    z=b(end)*a;
                else
                    return
                end
            case '/'
                if any(b(1:end-1)) || b(end)==0, return; end
                z=a/b(end);
        end
        st(top,:)=z;
    elseif code.arity(j)==0 && isfield(env,tok) && ~isempty(env.(tok))
        top=top+1;
        st(top,:)=env.(tok);
    else
        return
    end
    if any(~isfinite(st(top,:))), return; end
end
if top==1, row=st(1,:); end
end
%%@EDL:+edl/optLinear.m
function [plans,note] = optLinear(rows,lo,hi,integers,tol,budget)
%% Solve bounded affine models. Column 1:d contains slopes and d+1 the offset.
%% Budget counts candidate evaluations in the model, not solver iterations.
c=rows(1,1:end-1);
A=-rows(2:end,1:end-1);
b=rows(2:end,end);
plans=struct('point',{},'method',{},'bound',{},'proven',{});
note='';
try
    if any(integers) && exist('intlinprog','file')==2
        options=optimoptions('intlinprog','Display','off','MaxTime',10, ...
            'RelativeGapTolerance',0,'AbsoluteGapTolerance',0);
        [x,~,flag]=intlinprog(c(:),find(integers),A,b,[],[],lo(:),hi(:),options);
        if ~isempty(x)
            plans(end+1)=makePlan(x(:).','intlinprog',[],flag==1);
        end
    elseif ~any(integers) && exist('linprog','file')==2
        options=optimoptions('linprog','Display','none');
        [x,~,flag,~,lambda]=linprog(c(:),A,b,[],[],lo(:),hi(:),options);
        if ~isempty(x)
            bound=[];
            if flag==1 && isstruct(lambda) && isfield(lambda,'ineqlin')
                bound=lowerBound(c,A,b,lambda.ineqlin,lo,hi);
            end
            plans(end+1)=makePlan(x(:).','linprog',bound,false);
        end
    end
catch problem
    note=['Optional solver unavailable: ' problem.message];
end

%% Enumerate active sets for small continuous LPs and mixed-integer slices.
%% A proof for a mixed problem requires a bound for every slice.
free=find(~integers & hi>lo);
fixed=setdiff(1:numel(lo),free);
counts=hi(fixed)-lo(fixed)+1;
total=prod(counts);
d=numel(free);
if total>min(4096,budget), return; end
Af=[A(:,free);eye(d);-eye(d)];
k=size(Af,1);
if d==0 || total*round(exp(gammaln(k+1)-gammaln(d+1)-gammaln(k-d+1)))>8000
    return
end
sets=nchoosek(1:k,d);
best=Inf;
winner=[];
globalBound=Inf;
for j=0:total-1
    x=lo;
    idx=j;
    for h=1:numel(fixed)
        x(fixed(h))=lo(fixed(h))+mod(idx,counts(h));
        idx=floor(idx/counts(h));
    end
    xf=reshape(x(fixed),[],1);
    rhs=b-A(:,fixed)*xf;
    rhs=[rhs;hi(free).';-lo(free).'];
    if any(all(Af==0,2) & rhs < -tol), continue; end
    sliceBound=c(free)*lo(free).'+min(c(free),0)*(hi(free)-lo(free)).';
    for r=1:size(sets,1)
        active=sets(r,:);
        B=Af(active,:);
        if rcond(B)<1e-12, continue; end
        z=B\rhs(active);
        if ~all(isfinite(z)) || any(Af*z-rhs > 64*eps(max(1,abs(rhs)))), continue; end
        x(free)=z.';
        val=c*x.';
        if val<best
            best=val;
            winner=x;
        end
        mu=-(B.'\c(free).');
        candidate=lowerBound(c(free),B,rhs(active),mu,lo(free),hi(free));
        sliceBound=max(sliceBound,candidate);
    end
    globalBound=min(globalBound,sliceBound+reshape(c(fixed),1,[])*xf);
end
if ~isempty(winner)
    plans(end+1)=makePlan(winner,'LP vertices',globalBound,false);
end
end

function bound=lowerBound(c,A,b,mu,lo,hi)
%% Any nonnegative multiplier yields a valid Lagrangian lower bound in the box.
if isempty(mu), mu=zeros(0,1); else, mu=max(0,mu(:)); end
reduced=c+mu.'*A;
bound=max(reduced,0)*lo(:)+min(reduced,0)*hi(:)-mu.'*b;
end

function p=makePlan(point,method,bound,proof)
p=struct('point',point,'method',method,'bound',bound,'proven',proof);
end
%%@EDL:+edl/optTests.m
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
%%@EDL:+edl/optTheory.m
function t=optTheory(m,names,lo,hi,integers,planes,point,feasible)
%% Interpret the signed minimization objective. KKT diagnostics are not solver flags.
t=struct('curvature','unclassified','convexProblem',[],'hessian',[], ...
    'gradient',[],'active',[],'multipliers',[],'stationarity',[], ...
    'complementarity',[],'gapBound',[],'note','No deterministic quadratic proof available.');
d=numel(names);
if d==0 || d>64 || isfield(m,'callback') || ~isempty(m.chance.metric) || ~isempty(fieldnames(m.random)) || ...
        ~isempty(m.events) || ~isempty(m.matrix)
    return
end
%% A polynomial is represented by [x;1]'' Q [x;1] with symmetric Q.
unit=zeros(d+1); unit(end,end)=1;
env=struct();
for j=1:d
    a=zeros(d+1); a(end,j)=0.5; a(j,end)=0.5;
    env.(names{j})=a;
end
cn=fieldnames(m.constants);
for j=1:numel(cn)
    env.(cn{j})=m.constants.(cn{j})*unit;
end
mn=fieldnames(m.metrics);
for j=1:numel(mn)
    env.(mn{j})=polynomial(m.metrics.(mn{j}),env,unit);
end
Q=polynomial(m.objective,env,unit);
if isempty(Q) || any(~isfinite(Q(:))), return; end
if strcmp(m.sense,'max'), Q=-Q; end
H=2*Q(1:d,1:d);
grad=H*point(:)+2*Q(1:d,end);
if any(~isfinite([H(:);grad])), return; end
t.hessian=H;
t.gradient=grad;
e=eig(H);
if ~any(H(:))
    t.curvature='affine';
elseif min(e)>=0
    t.curvature='convex';
elseif max(e)<=0
    t.curvature='concave';
else
    t.curvature='indefinite';
end
if size(planes,1)~=numel(edl.residuals(m))
    t.note='Signed objective classified. Constraint geometry unknown.';
    return
end
if any(integers)
    t.note='Signed objective classified. Integrality precludes a continuous KKT check.';
    return
end
t.convexProblem=min(e)>=0;
if ~feasible || ~t.convexProblem
    t.note='KKT bound requires a feasible continuous convex model with affine constraints.';
    return
end
%% Rows are signed margins >=0 in residual order, then lower and upper bounds.
if isempty(planes), planes=zeros(0,d+1); end
A=[planes(:,1:d);eye(d);-eye(d)];
b=[planes(:,end);-lo(:);hi(:)];
slack=A*point(:)+b;
act=find(slack<=max(1e-8,m.search.tolerance).*(1+abs(b)));
mu=zeros(size(slack));
res=grad;
%% Coordinate minimization of ||gradient - A' * mu|| with nonnegative multipliers.
for sweep=1:500
    old=res;
    for j=act(:).'
        a=A(j,:);
        if a*a.'==0, continue; end
        new=max(0,mu(j)+a*res/(a*a.'));
        res=res-(new-mu(j))*a.';
        mu(j)=new;
    end
    if norm(old-res,Inf)<=1e-12*(1+norm(grad,Inf)), break; end
end
t.active=act;
t.multipliers=mu;
t.stationarity=norm(grad-A.'*mu,Inf);
t.complementarity=norm(mu.*slack,Inf);
%% For any mu>=0, a tangent of the convex Lagrangian bounds the optimum below.
%% Minimizing that tangent on the box yields an upper bound on the objective gap.
res=grad-A.'*mu;
if all(slack>=-128*eps(max(1,abs(b))))
    t.gapBound=max(0,mu.'*slack-sum(min(res.*(lo(:)-point(:)),res.*(hi(:)-point(:)))));
end
t.note=['Signed minimization objective. Multipliers follow signed residuals, lower bounds, ' ...
    'upper bounds. The tangent gap is a numerical diagnostic for the mathematical model.'];
end

function q=polynomial(s,env,unit)
q=[];
code=edl.expr(s);
st=cell(1,numel(code.tokens));
top=0;
for j=1:numel(code.tokens)
    tok=code.tokens{j};
    if code.arity(j)==0
        if isfinite(code.num(j))
            z=code.num(j)*unit;
        elseif isfield(env,tok)
            z=env.(tok);
        else
            return
        end
    elseif code.arity(j)==1
        if strcmp(tok,'neg'), z=-st{top};
        elseif strcmp(tok,'pos'), z=st{top};
        else, return; end
    elseif code.arity(j)==2
        a=st{top-1}; b=st{top};
        switch tok
            case '+', z=a+b;
            case '-', z=a-b;
            case '*', z=product(a,b);
            case '/'
                if nnz(b)~=1 || b(end,end)==0, return; end
                z=a/b(end,end);
            case '^'
                if nnz(b)~=1 || b(end,end)~=2, return; end
                z=product(a,a);
            otherwise, return
        end
    else
        return
    end
    if isempty(z) || any(~isfinite(z(:))), return; end
    top=top+1-code.arity(j);
    st{top}=z;
end
if top==1, q=st{1}; end
end

function z=product(a,b)
if nnz(a)==(a(end,end)~=0)
    z=a(end,end)*b;
elseif nnz(b)==(b(end,end)~=0)
    z=b(end,end)*a;
elseif nnz(a(1:end-1,1:end-1))==0 && nnz(b(1:end-1,1:end-1))==0
    u=a(:,end); u(1:end-1)=2*u(1:end-1);
    v=b(:,end); v(1:end-1)=2*v(1:end-1);
    z=(u*v.'+v*u.')/2;
else
    z=[];
end
end
%%@EDL:+edl/optimize.m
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
%%@EDL:+edl/plotRun.m
function plotRun(ax,o,k,mode)
%% Draw only measurements available for the current action.
if nargin<3||isempty(k),fields=fieldnames(o.model.metrics);k=fields{1};end
[modes,preferred]=edl.chartOptions(o);
if nargin<4,mode=preferred;end
assert(any(strcmp(modes,mode)),'This chart is unavailable for the current study.');
assert(isfield(o.model.metrics,k),'Unknown output metric.');
if isa(ax,'matlab.ui.control.Image')
    ax.UserData=chartImage(o,k,mode);
    return
end
legend(ax,'off');cla(ax,'reset');hold(ax,'on');
teal=[.02 .46 .42];blue=[.14 .32 .55];gold=[.83 .38 .08];
switch mode
    case {'Feasible region','Revised region'}
        [x,y,best,plan,label]=polygonData(o,mode);
        if numel(x)>3,fill(ax,x,y,[.82 .96 .94],'EdgeColor','none','HandleVisibility','off');end
        plot(ax,x,y,'-o','Color',teal,'LineWidth',1.8,'DisplayName','Boundary');
        plot(ax,best(1),best(2),'o','Color',blue,'MarkerFaceColor',blue,'MarkerSize',10,'DisplayName','Optimum');
        if ~isempty(plan),plot(ax,plan(1),plan(2),'x','LineWidth',2,'Color',gold,'MarkerSize',13,'DisplayName','Plan');end
        legend(ax,'show','Location','best');xlabel(ax,'x');k='y';axis(ax,'padded');
    case {'Means','Difference'}
        n=numel(o.rows);v=zeros(n,3);
        for j=1:n
            if strcmp(mode,'Difference'),v(j,:)=o.rows(j).adjusted.(k);
            else,v(j,:)=o.rows(j).intervals.(k);end
        end
        errorbar(ax,(1:n)',v(:,1),v(:,1)-v(:,2),v(:,3)-v(:,1),'o','Color',teal,'LineWidth',1.7);
        if strcmp(mode,'Difference'),yline(ax,0,'--');label='Adjusted difference vs. reference';
        else,label='Scenario means and confidence intervals';end
        xlim(ax,[.5 n+.5]);xticks(ax,1:n);xticklabels(ax,{o.rows.name});xlabel(ax,'Scenario');
    case 'Noise'
        plot(ax,[o.rows.search],'-o','Color',blue);plot(ax,[o.rows.confirmation],'-s','Color',teal);
        legend(ax,{'Search','Independent check'},'Location','best');label='Objective stability';k='Objective';xlabel(ax,'Trial');
    case 'Sensitivity'
        values=arrayfun(@(b)b.metrics.(k),o.rows);
        valid=[o.rows.feasible];u=[o.rows.input];v=values;v(~valid)=NaN;
        plot(ax,u,v,'-o','Color',teal,'LineWidth',1.6);
        plot(ax,u(~valid),values(~valid),'x','Color',gold,'MarkerSize',11);
        xlabel(ax,o.key,'Interpreter','none');label='Sensitivity   /   crosses indicate rejected points';
    case 'Value'
        bar(ax,1,o.result.metrics.(k),'FaceColor',teal);xticks(ax,1);xticklabels(ax,{'Decision'});
        label='Deterministic value';
    case 'Distribution'
        histogram(ax,o.result.run.samples.(k),'FaceColor',teal);xlabel(ax,k,'Interpreter','none');
        label='Replication distribution';k='Count';
    case 'Trace'
        z=o.result.run;f=fieldnames(z.trace(1).before);
        label='First trajectory';
        if isfield(z.trace,'step')&&any(diff([z.trace.time])>1)
            %% Do not join the saved terminal value across missing intermediate steps.
            z.trace=z.trace(1:end-1);label='First trajectory (initial steps only)';
        elseif isfield(z.trace,'clocks')&&z.trace(end).time<o.model.warmup+o.model.duration
            label='First trajectory (initial events only)';
        end
        for j=1:numel(f)
            states=arrayfun(@(a)a.after.(f{j}),z.trace);
            y=[z.trace(1).before.(f{j}) states(:)'];
            stairs(ax,[0 z.trace.time],y,'LineWidth',1.4);
        end
        legend(ax,f,'Interpreter','none','Location','best');xlabel(ax,'Time / step');k='State';
    case {'Search','Alternatives'}
        h=o.search.history;valid=[h.feasible];u=1:numel(h);
        if strcmp(mode,'Search')
            v=[h.objective];k='Objective';label='Search';xlabel(ax,'Evaluation');
        else
            v=arrayfun(@(q)q.metrics.(k),h);label=['Candidate scores / ' o.model.horizon];
            if numel(o.search.names)==1
                key=o.search.names{1};u=arrayfun(@(q)q.x.(key),h);
                xlabel(ax,key,'Interpreter','none');
            else
                xlabel(ax,'Candidate');
            end
            if strcmp(o.model.objective2,k),yline(ax,o.model.threshold,':','Target','Color',gold);end
        end
        plot(ax,u(valid),v(valid),'o','Color',teal,'MarkerSize',7,'LineWidth',1.6);
        if any(~valid)
            plot(ax,u(~valid),v(~valid),'x','Color',gold,'MarkerSize',9,'LineWidth',1.6);
            label=[label '   /   crosses indicate rejected points'];
        end
    case 'Convergence'
        r=o.result;z=r.run;v=r.convergence.(k);
        errorbar(ax,v(:,1),v(:,2),v(:,2)-v(:,3),v(:,4)-v(:,2),'-o','Color',teal,'LineWidth',1.4);
        if isfield(z.exact,k),yline(ax,z.exact.(k),'--','Exact window','Color',blue);end
        if strcmp(o.model.horizon,'window')&&strcmp(o.model.objective2,k)
            yline(ax,o.model.threshold,':','Target','Color',gold);
        end
        xlabel(ax,'Replications');label='Measurement window / pointwise intervals';
end
ylabel(ax,k,'Interpreter','none');title(ax,label,'Interpreter','none');grid(ax,'on');box(ax,'off');hold(ax,'off');
end

function img=chartImage(o,k,mode)
%% Off-screen RGB renderer for MATLAB Online. No figure, display server or GPU.
W=1320;H=460;L=153;R=W-57;T=69;B=H-83;
canvas=java.awt.image.BufferedImage(W,H,1);g=canvas.createGraphics();
guard=onCleanup(@()g.dispose()); %#ok<NASGU>
g.setRenderingHint(java.awt.RenderingHints.KEY_ANTIALIASING,java.awt.RenderingHints.VALUE_ANTIALIAS_ON);
rgb=@(hex)java.awt.Color(int32(hex2dec(hex)));
ink=rgb('122E42');grid=rgb('D8E6EF');teal=rgb('007C72');blue=rgb('215BB3');gold=rgb('C7530B');
g.setColor(rgb('FFFFFF'));g.fillRect(0,0,W,H);
g.setFont(java.awt.Font('SansSerif',0,20));
refs=[];refNames={};refColors={};names={};labels={};ci=[];edges=[];ok=[];connect=false;
colors={teal,blue,rgb('843DC7'),rgb('C63969'),rgb('2D8512'),gold};
switch mode
    case {'Feasible region','Revised region'}
        [x,y,best,plan,title]=polygonData(o,mode);k='y';xl='x';
        names={'Boundary','Optimum'};colors={teal,blue,gold};
        if ~isempty(plan),names{end+1}='Plan';end
    case {'Means','Difference'}
        x=1:numel(o.rows);labels={o.rows.name};xl='Scenario';field='intervals';title='Scenario means and confidence intervals';
        if strcmp(mode,'Difference')
            title='Adjusted difference vs. reference';field='adjusted';refs=0;refColors={blue};refNames={'Reference'};
        end
        a=zeros(3,numel(x));for i=x,a(:,i)=reshape(o.rows(i).(field).(k),3,1);end
        y=a(1,:);ci=a(2:3,:);
    case 'Noise'
        title='Objective stability';xl='Trial';k='Objective';x=1:numel(o.rows);
        y=[[o.rows.search];[o.rows.confirmation]];names={'Search','Independent check'};colors={blue,teal};connect=true;
    case 'Sensitivity'
        title='Sensitivity';xl=o.key;x=[o.rows.input];ok=[o.rows.feasible];connect=true;
        y=arrayfun(@(a)a.metrics.(k),o.rows);
    case 'Value'
        title='Deterministic value';xl='Decision';x=1;edges=[.7 1.3];y=o.result.metrics.(k);labels={sprintf('%.8g',y)};
    case 'Distribution'
        title='Replication distribution';xl=k;[y,edges]=histcounts(o.result.run.samples.(k));
        x=edges(1:end-1)+diff(edges)/2;k='Count';
    case 'Trace'
        title='First trajectory';xl='Time / step';k='State';tr=o.result.run.trace;names=fieldnames(tr(1).before);
        if isfield(tr,'step')&&any(diff([tr.time])>1)
            tr=tr(1:end-1);title='First trajectory (initial steps only)';
        elseif isfield(tr,'clocks')&&tr(end).time<o.model.warmup+o.model.duration
            title='First trajectory (initial events only)';
        end
        x=[0 tr.time];y=zeros(numel(names),numel(x));
        for i=1:numel(names)
            key=names{i};a=arrayfun(@(b)b.after.(key),tr);y(i,:)=[tr(1).before.(key) a(:)'];
        end
    case {'Search','Alternatives'}
        h=o.search.history;x=1:numel(h);ok=[h.feasible];
        if strcmp(mode,'Search')
            title='Search';xl='Evaluation';k='Objective';y=[h.objective];
        else
            title=['Candidate scores / ' o.model.horizon];xl='Candidate';y=arrayfun(@(a)a.metrics.(k),h);
            if numel(o.search.names)==1,xl=o.search.names{1};x=arrayfun(@(a)a.x.(xl),h);end
        end
    case 'Convergence'
        title='Measurement window / pointwise intervals';xl='Replications';a=o.result.convergence.(k)';
        x=a(1,:);y=a(2,:);ci=a(3:4,:);connect=true;
        if isfield(o.result.run.exact,k),refs=o.result.run.exact.(k);refNames={'Exact window'};refColors={blue};end
end
if (strcmp(mode,'Alternatives')||(strcmp(mode,'Convergence')&&strcmp(o.model.horizon,'window')))&&strcmp(o.model.objective2,k)
    refs(end+1)=o.model.threshold;refNames{end+1}='Target';refColors{end+1}=gold;
end
if isempty(ok),ok=true(1,numel(x));end
if any(~ok),names={'o  Feasible','x  Rejected'};colors={teal,gold};end
%% Use the full extents, including error limits, targets and bar baselines.
extents=[y(:);ci(:);refs(:)];if ~isempty(edges),extents(end+1)=0;end
region=any(strcmp(mode,{'Feasible region','Revised region'}));extra=[];
if region&&~isempty(plan),extra=plan(1);extents(end+1)=plan(2);end
[xb,xt]=chartScale([x(:);edges(:);extra],7);[yb,yt]=chartScale(extents,5);
if ~isempty(labels),xb=[.5 numel(x)+.5];xt=x;end
if numel(labels)>8,labels={};xt=unique(round(linspace(1,numel(x),8)));xl='Scenario index';end
px=@(z)round(L+(R-L)*(z-xb(1))/diff(xb));py=@(z)round(B-(B-T)*(z-yb(1))/diff(yb));
g.setColor(ink);g.setFont(java.awt.Font('SansSerif',1,26));chartText(g,title,21,39,0);
g.setFont(java.awt.Font('SansSerif',0,20));fm=g.getFontMetrics();pos=R;
keys=[names(:)' refNames];palette=[colors(1+mod(0:numel(names)-1,numel(colors))) refColors];
for i=numel(keys):-1:1
    w=double(fm.stringWidth(keys{i}));if pos-w<610,break;end
    g.setColor(palette{i});chartText(g,keys{i},pos,39,1);pos=pos-w-38;
end
g.setColor(ink);chartText(g,xl,(L+R)/2,H-12,.5);
g.rotate(-pi/2);chartText(g,k,-(B+T)/2,31,.5);g.rotate(pi/2);
for i=1:numel(xt)
    u=px(xt(i));g.setColor(grid);g.drawLine(u,T,u,B);g.setColor(ink);s=sprintf('%.6g',xt(i));
    if ~isempty(labels),s=labels{i};if fm.stringWidth(s)>(R-L)/numel(labels)-6,s=sprintf('#%d',i);end,end
    chartText(g,s,u,B+32,.5);
end
for t=yt
    v=py(t);g.setColor(grid);g.drawLine(L,v,R,v);g.setColor(ink);chartText(g,sprintf('%.6g',t),L-12,v+7,1);
end
g.setStroke(java.awt.BasicStroke(single(2.5)));
for i=1:numel(refs)
    g.setColor(refColors{i});v=py(refs(i));d=13;if strcmp(refNames{i},'Target'),d=4;end
    for u=L:d+8:R,g.drawLine(u,v,min(R,u+d),v);end
end
%% Preserve the sequence of observations and break lines at rejected inputs.
X=px(x);Y=py(y);
if region
    if numel(X)>3
        g.setColor(rgb('D3F0EA'));g.fillPolygon(int32(X),int32(Y),numel(X));
    end
    g.setColor(teal);g.drawPolyline(int32(X),int32(Y),numel(X));
    for i=1:numel(X)-1,g.fillOval(X(i)-5,Y(i)-5,10,10);end
    u=px(best(1));v=py(best(2));g.setColor(blue);g.fillOval(u-10,v-10,20,20);
    if ~isempty(plan)
        u=px(plan(1));v=py(plan(2));g.setColor(gold);g.setStroke(java.awt.BasicStroke(single(4)));
        g.drawLine(u-12,v-12,u+12,v+12);g.drawLine(u-12,v+12,u+12,v-12);
    end
elseif ~isempty(edges)
    g.setColor(teal);base=py(0);e=px(edges);
    for i=find(y~=0),g.fillRect(e(i),min(base,Y(i)),max(1,e(i+1)-e(i)-2),max(1,abs(base-Y(i))));end
    g.setColor(ink);g.drawLine(L,base,R,base);
elseif strcmp(mode,'Trace')
    u=repelem(X,2);
    for j=1:size(y,1)
        v=repelem(Y(j,:),2);g.setColor(colors{1+mod(j-1,numel(colors))});
        g.drawPolyline(int32(u(2:end)),int32(v(1:end-1)),numel(u)-1);
    end
else
    for j=1:size(y,1)
        c=colors{j};g.setColor(c);V=Y(j,:);
        if connect
            for i=find(ok(1:end-1)&ok(2:end)),g.drawLine(X(i),V(i),X(i+1),V(i+1));end
        end
        ids=1:numel(X);
        if ~connect&&numel(ids)>2000,[~,ids]=unique([X(:) V(:) ok(:)],'rows');ids=ids(:)';end
        for i=ids
            u=X(i);v=V(i);g.setColor(c);
            if ~isempty(ci)
                p=py(ci(1,i));q=py(ci(2,i));g.drawLine(u,p,u,q);g.drawLine(u-8,p,u+8,p);g.drawLine(u-8,q,u+8,q);
            end
            if ~ok(i)
                g.setColor(gold);g.drawLine(u-6,v-6,u+6,v+6);g.drawLine(u-6,v+6,u+6,v-6);
            elseif j==2
                g.drawRect(u-5,v-5,10,10);
            else
                g.drawOval(u-6,v-6,12,12);
            end
        end
    end
end
%% TYPE_INT_RGB packs each pixel as 0x00RRGGBB in row-major order.
buf=canvas.getRaster().getDataBuffer();raw=typecast(int32(buf.getData()),'uint8');
pixels=reshape(raw,4,W,H);[~,~,order]=computer;channels=[3 2 1];if order=='B',channels=[2 3 4];end
img=permute(pixels(channels,:,:),[3 2 1]);
end

function [bounds,ticks]=chartScale(z,n)
lo=min(z);hi=max(z);gap=hi-lo;
if gap==0,gap=max(1,abs(lo)*.1);lo=lo-gap/2;hi=hi+gap/2;end
bounds=[lo-.06*gap hi+.06*gap];unit=10^floor(log10(gap/n));
steps=unit*[1 2 2.5 5 10];step=steps(find(steps>=gap/n,1));
if all(z==fix(z)),step=max(1,ceil(step));end
ticks=(ceil(lo/step):floor(hi/step))*step;
end

function chartText(g,s,x,y,alignment)
fm=g.getFontMetrics();x=x-alignment*double(fm.stringWidth(s));
g.drawString(char(s),int32(round(x)),int32(round(y)));
end

function [x,y,best,plan,label]=polygonData(o,mode)
%% Sort the verified vertices around their centroid for the convex boundary.
q=o.corners;if strcmp(mode,'Revised region'),q=q.alternate;end
v=q.vertices;d=v-mean(v,1);[~,idx]=sort(atan2(d(:,2),d(:,1)));
idx=[idx;idx(1)];x=v(idx,1).';y=v(idx,2).';best=q.bestPoint;plan=o.model.labStudy.plan;
label=sprintf('%s   /   Z = %.7g',mode,q.bestScore);
if ~isempty(plan)
    if q.planFeasible,label=[label '   /   plan feasible'];else,label=[label '   /   plan rejected'];end
end
end
%%@EDL:+edl/report.m
function a=report(o)
%% Plain lines shared by the app and the printable report.
m=o.model;
a={['# ' m.title],sprintf('%s    |    %.3f s    |    %s',o.action,o.seconds,o.version)};
if isfield(o,'corners'),a=[a reshape(o.corners.lines,1,[])];end
if isfield(o,'result')
    r=o.result;z=r.run;
    if ~o.feasible
        a{end+1}='لم يجتز المرشح القيود في البحث أو التحقق. القيم أدناه للتشخيص فقط.';
    elseif o.certified
        a{end+1}='الحل أمثل ضمن النموذج ومجال البحث والسماحات العددية.';
    elseif strcmp(o.action,'evaluate')
        a{end+1}='تقييم قرار ثابت ضمن القيود. لم يجر بحث عن بدائل.';
    else
        a{end+1}='مرشح مستوفٍ وفق الحساب الحالي. لم تثبت أمثليته الشاملة.';
    end
    a{end+1}=o.status;
    a{end+1}=['x = ' jsonencode(r.x)];
    a{end+1}=sprintf('objective = %.10g    |    horizon = %s',r.objective,m.horizon);
    a{end+1}=['decision metrics = ' jsonencode(r.metrics)];
    a{end+1}=['constraint margins = ' mat2str(r.residuals,7)];
    if ~isempty(fieldnames(r.steady)),a{end+1}=['steady metrics = ' jsonencode(r.steady)];end
    if ~isempty(r.attainment)
        a{end+1}=sprintf('تحقيق الحد في التكرارات الفردية ضمن نافذة القياس  %.3f%%',100*r.attainment);
        a{end+1}='قيد متوسط الأداء يختلف عن اشتراط النجاح في نسبة محددة من التكرارات.';
        if ~r.analytic && ~isempty(r.supported) && ~r.supported
            a{end+1}='تنبيه. فاصل الثقة لا يدعم تجاوز حد المتوسط بالكامل.';
        end
    end
    if ~isempty(fieldnames(r.probability)),a{end+1}=['Chance constraint = ' jsonencode(r.probability)];end
    a{end+1}='# مخرجات نافذة القياس والتحقق';
    a{end+1}=sprintf('n = %d    seed = %d    CI = %.3f%%    work = %g',z.n,z.seed,100*m.confidence,z.work);
    if strcmp(m.horizon,'steady'),a{end+1}='الفواصل التالية لنافذة القياس فقط. قرار الاستقرار يعتمد على الحل التحليلي.';end
    f=fieldnames(r.intervals);
    for j=1:numel(f)
        k=f{j};v=r.intervals.(k);
        a{end+1}=sprintf('%s     mean %.9g     [%.9g, %.9g]',k,v(1),v(2),v(3));
        if isfield(z.exact,k),a{end+1}=sprintf('exact = %.10g     |error| = %.4g',z.exact.(k),r.errors.(k));
        elseif isfield(r.errors,k),a{end+1}=sprintf('|error vs. user reference| = %.6g',r.errors.(k));end
        if z.n>1 && v(2)==v(3),a{end+1}='تنبيه. ثبات العينة لا يستبعد أحداثًا نادرة.';end
    end
    a{end+1}='الفواصل تخص كل متوسط على حدة. الاتفاق العددي مع معادلة لا يثبت مطابقة الواقع.';
    a{end+1}=['Precision and stopping = ' jsonencode(o.pilot)];
    a{end+1}=['Approximate n for a future run = ' jsonencode(r.suggested)];
    a{end+1}=['Input diagnostics = ' jsonencode(z.diagnostics)];
    if strcmp(o.action,'optimize')
        s=o.search;
        a{end+1}='# طريقة الحل وفحص الأمثلية';
        a{end+1}=sprintf('%s / %s / %s     visited = %d    exhaustive = %d',s.domain,s.structure,s.method,s.evaluated,s.exhaustive);
        a{end+1}=s.reason;
        a{end+1}=sprintf('search seed = %d   sample budget per point = %d    search objective = %.10g',m.seed,m.search.runs,o.candidate.objective);
        for j=1:numel(s.comparison),a{end+1}=jsonencode(s.comparison(j));end
        a{end+1}=['Theory for signed minimization = ' jsonencode(s.theory)];
        if s.evaluated<=30
            for j=1:numel(s.history)
                b=s.history(j);
                a{end+1}=sprintf('%s   f = %.8g   feasible = %d   %s',jsonencode(b.x),b.objective,b.feasible,jsonencode(b.metrics));
                if ~isempty(fieldnames(b.steady)),a{end+1}=['steady = ' jsonencode(b.steady)];end
            end
        end
    end
    if ~isempty(fieldnames(z.math))
        a{end+1}='# الحل الرياضي وترتيب الحالات';
        f=fieldnames(z.math);
        for j=1:numel(f)
            k=f{j}; v=z.math.(k);
            if isnumeric(v)&&numel(v)>400,a{end+1}=[k '  ' mat2str(size(v)) '  see result.mat'];
            else,a{end+1}=[k ' = ' jsonencode(v)];end
        end
    end
    if ~isempty(z.trace)
        a{end+1}='# أول انتقالات المسار الأول';
        for j=1:min(10,numel(z.trace)),a{end+1}=jsonencode(z.trace(j));end
        a{end+1}='القيمة null في ساعة الحدث تعني أن الساعة غير نشطة.';
    end
else
    if strcmp(o.action,'compare')
        a{end+1}='تجارب ثابتة دون تصفية بقيود الأمثلية. المقارنة مع الصف الأول.';
        a{end+1}='الفروق محسوبة بطرح متوسط الصف الأول من متوسط كل بديل، وتخص نافذة القياس أو الخطوة النهائية.';
        if strcmp(m.stopping.mode,'sequential')
            a{end+1}='تستخدم المقارنة عدد تكرارات ثابتًا لكل صف. التوقف المتسلسل يخص التقييم والأمثلية.';
        end
        diffLabel='Welch';
        if m.paired
            a{end+1}='استخدمت الأرقام العشوائية المشتركة وحُسبت الفروق بين التكرارات المقترنة. التصحيح لكل مؤشر.';
            diffLabel='Paired';
        else
            a{end+1}='الفروق تخص متوسطات عينات مستقلة. التصحيح يشمل كل البدائل للمؤشر نفسه.';
        end
        a{end+1}=sprintf('n = %d    nominal confidence = %.4g',m.runs,m.confidence);
        for j=1:numel(o.rows)
            b=o.rows(j);a{end+1}=['# ' b.name];a{end+1}=['x = ' jsonencode(b.x)];
            if ~isempty(fieldnames(b.constants)),a{end+1}=['constants = ' jsonencode(b.constants)];end
            a{end+1}=sprintf('seed = %d    warm-up = %g    duration = %g    steps = %g',b.seed,b.warmup,b.duration,b.steps);
            f=fieldnames(b.intervals);
            for i=1:numel(f)
                k=f{i};a{end+1}=[k '   mean / CI = ' mat2str(b.intervals.(k),7)];
                if j>1
                    a{end+1}=[diffLabel ' difference / CI = ' mat2str(b.difference.(k),7)];
                    a{end+1}=['Bonferroni / CI = ' mat2str(b.adjusted.(k),7)];
                end
            end
            a{end+1}=['exact = ' jsonencode(b.exact) '    steady = ' jsonencode(b.steady)];
        end
    else
        if strcmp(o.action,'noise')
            a{end+1}='تتغير البذرة وحجم عينة البحث. التحقق مستقل عن البحث في كل صف. التقييم التحليلي لا يتأثر بضوضاء العينة.';
        else
            a{end+1}=['Sensitivity to ' o.key];
            a{end+1}='المرشح في الصف غير المستوفي للتشخيص فقط.';
            a{end+1}='المقاييس تخص أفق القرار، وفواصل الثقة تخص متوسطات المحاكاة في نافذة القياس لكل صف على حدة.';
        end
        for j=1:numel(o.rows),a{end+1}=jsonencode(o.rows(j));end
    end
end
a=[a(:);edl.formulation(m)];
end
%%@EDL:+edl/residuals.m
function g=residuals(m)
%% Convert a constraint into signed margins. Two inequalities enforce equality.
g={};
for j=1:numel(m.constraints)
    t=strtrim(m.constraints{j});
    assert(isrow(t) && ~isempty(t),'Each constraint needs one expression.');
    depth=cumsum((t=='(')-(t==')'));
    assert(all(depth>=0) && depth(end)==0,'Unbalanced parentheses in constraint.');
    while numel(t)>1 && t(1)=='(' && t(end)==')'
        if any(depth(1:end-1)==0),break;end
        t=strtrim(t(2:end-1));
        depth=cumsum((t=='(')-(t==')'));
    end
    %% Only the outer comparison determines the margin. Leave comparisons
    %% inside where(...) and arithmetic subexpressions to the expression parser.
    [a,b,ops]=regexp(t,'[<>=!~]+','start','end','match');
    outer=depth(a)==0;
    a=a(outer); b=b(outer); ops=ops(outer);
    if isempty(a)
        g{end+1}=t;
    else
        assert(numel(a)==1 && any(strcmp(ops{1},{'>=','<=','=='})), ...
            'Use one outer >=, <= or == comparison per constraint, or a signed margin.');
        lhs=t(1:a-1); rhs=t(b+1:end);
        if strcmp(ops{1},'<='), tmp=lhs; lhs=rhs; rhs=tmp; end
        h=['(' lhs ')-(' rhs ')']; g{end+1}=h;
        if strcmp(ops{1},'=='),g{end+1}=['-(' h ')'];end
    end
end
if ~isempty(m.objective2)
    t=sprintf('(%s)-(%.17g)',m.objective2,m.threshold);
    if strcmp(m.sense2,'min'),t=['-(' t ')'];end
    g{end+1}=t;
end
for j=1:numel(g), edl.expr(g{j}); end
end
%%@EDL:+edl/sample.m
function [y,stats] = sample(spec,n)
%% Draw from one continuous law with the current generator.
%% {normal,mean,sd}, {uniform,a,b}, {exp,mean,0}, {weibull,shape,scale}.
%% Diagnostics use known distribution parameters, not a fitted distribution.
if ~iscell(spec) || numel(spec)~=3 || ...
        ~((ischar(spec{1}) && isrow(spec{1})) || (isstring(spec{1}) && isscalar(spec{1})))
    error('EDL:Distribution','Specify {law, first parameter, second parameter}.');
end
law=char(spec{1}); a=spec{2}; b=spec{3};
validateattributes(a,{'numeric'},{'real','finite','scalar'});
validateattributes(b,{'numeric'},{'real','finite','scalar'});
validateattributes(n,{'numeric'},{'real','finite','scalar','integer','>=',1,'<=',1e6});
a=double(a); b=double(b); n=double(n);
u=min(max(rand(n,1),realmin),1-eps/2);
switch lower(law)
    case 'uniform'
        if b<=a, error('EDL:Uniform','A uniform upper endpoint must exceed its lower endpoint.'); end
        y=a+(b-a)*u;
        mu=a/2+b/2; sigma=(b-a)/sqrt(12);
        F=(y-a)/(b-a);
    case 'normal'
        if b<=0, error('EDL:Normal','Normal standard deviation must be positive.'); end
        y=a-b*sqrt(2)*erfcinv(2*u);
        mu=a; sigma=b;
        F=0.5*erfc(-(y-a)/(b*sqrt(2)));
    case 'exp'
        if a<=0 || b~=0, error('EDL:Exp','Use a positive exponential mean and a zero placeholder.'); end
        y=-a*log1p(-u);
        mu=a; sigma=a;
        F=-expm1(-y/a);
    case 'weibull'
        if min(a,b)<=0, error('EDL:Weibull','Weibull shape and scale must be positive.'); end
        y=b*(-log1p(-u)).^(1/a);
        %% Keep moments in log space. For concentrated Weibull laws expand
        %% exp(logGamma(1+2q)-2*logGamma(1+q))-1 through q^4, q=1/shape.
        q=1/a; g=gammaln(1+q);
        mu=exp(log(b)+g);
        if q<1e-4
            zeta3=1.2020569031595943;
            sigma=(mu*q)*sqrt(pi^2/6-2*zeta3*q+19*pi^4*q^2/360);
        else
            g2=gammaln(1+2*q);
            sigma=exp(log(b)+(g2+log(-expm1(2*g-g2)))/2);
        end
        F=-expm1(-(y/b).^a);
    otherwise
        error('EDL:Distribution','Unknown distribution %s.',law);
end
if any(~isfinite(y)) || ~isfinite(mu) || ~isreal(sigma) || ~isfinite(sigma) || any(~isfinite(F))
    error('EDL:Scale','Invalid distribution scale. Rescale the inputs.');
end
if nargout<2, return; end
%% Two-sided one-sample Kolmogorov statistic and approximate null tail.
%% Use the small-argument expansion to avoid cancellation near probability one.
F=sort(F); i=(1:n)';
D=max([max(i/n-F), max(F-(i-1)/n)]);
z=sqrt(n)*D;
j=(1:32)';
if z==0
    p=1;
elseif z<1
    p=1-sqrt(2*pi)/z*sum(exp(-((2*j-1).^2)*pi^2/(8*z^2)));
else
    p=2*sum((-1).^(j-1).*exp(-2*(j*z).^2));
end
rho=NaN;
if n>2
    h=u(1:end-1); k=u(2:end);
    h=h-mean(h); k=k-mean(k);
    den=norm(h)*norm(k);
    if den>0, rho=(h'*k)/den; end
end
%% Binary scaling protects the empirical moments from avoidable overflow.
peak=max(abs(y)); scale=1;
if peak>0, [~,exponent]=log2(peak); scale=pow2(exponent-1); end
z=y/scale; avg=mean(z); centered=z-avg; shift=mean(centered);
empiricalMean=scale*(avg+shift);
empiricalSD=scale*(norm(centered-shift)/sqrt(max(1,n-1)));
if ~isfinite(empiricalMean) || ~isfinite(empiricalSD)
    error('EDL:Scale','Invalid empirical moments. Rescale the inputs.');
end
stats=struct('law',law,'n',n,'expected',mu,'mean',empiricalMean,...
    'theoretical_sd',sigma,'sd',empiricalSD,'D',D,'KS',min(1,max(0,p)),...
    'lag',rho,'test','Approximate two-sided KS p; lag 1 of source uniforms');
end
%%@EDL:+edl/simRules.m
function r=simRules(m)
%% Compile the transition expressions once, before any clock is advanced.
s=fieldnames(m.states); r=m.events;
if isempty(r) || ~isstruct(r) || isempty(s) || numel(r)>100 || numel(s)>100
    error('EDL:Events','Use 1 to 100 states and 1 to 100 event definitions.');
end
if numel(unique({r.name}))~=numel(r)
    error('EDL:Events','Event names must be distinct.');
end
validateattributes(m.duration,{'numeric'},{'scalar','real','finite','positive'});
validateattributes(m.warmup,{'numeric'},{'scalar','real','finite','nonnegative'});
if ~isfinite(m.duration+m.warmup) || m.duration+m.warmup<=m.warmup
    error('EDL:Time','Measurement window is too small or too large for this clock.');
end
for i=1:numel(s)
    v=m.states.(s{i});
    validateattributes(v,{'numeric'},{'numel',2,'real','finite','nonnegative'});
    if v(1)>v(2)
        error('EDL:State','State %s starts outside its bounds.',s{i});
    end
end
for j=1:numel(r)
    if isempty(r(j).name) || ~any(strcmp(r(j).clock,{'rate','fixed','weibull'}))
        error('EDL:Clock','Each named event needs a rate, fixed or weibull clock.');
    end
    if strcmp(r(j).clock,'weibull')
        validateattributes(r(j).shape,{'numeric'},{'scalar','real','finite','positive'});
    end
    if ~isfield(r,'enabled') || isempty(r(j).enabled)
        r(j).enabled='1';
    end
    r(j).enabled=edl.expr(r(j).enabled);
    r(j).value=edl.expr(r(j).value);
    if ~isstruct(r(j).set) || ~isscalar(r(j).set)
        error('EDL:Update','Every event must define a set object.');
    end
    a=fieldnames(r(j).set);
    if ~all(ismember(a,s)), error('EDL:Update','An event updates an undeclared state.'); end
    for k=1:numel(a)
        r(j).set.(a{k})=edl.expr(r(j).set.(a{k}));
    end
    r(j).targets=a;
end
end
%%@EDL:+edl/simTests.m
function ok=simTests()
%% Independent numerical and event-semantic checks. Run with edl.simTests().
saved=rng; restore=onCleanup(@()rng(saved)); %#ok<NASGU>
rng(703,'twister');
base=rng;
m.states=struct('a',[0,1],'b',[0,1]);
m.metrics=struct('both','a*b');
m.events=[struct('name','first','clock','fixed','value','2','enabled','1-a','set',struct('a','1')),...
    struct('name','second','clock','fixed','value','5','enabled','1-b','set',struct('b','1'))];
m.duration=6; m=edl.model(m);
for n=[1 2 40]
    o=edl.simulate(m,struct(),n,703,true);
    assert(isequal([o.trace.time],[2 5 6]) && all(abs(o.samples.both-1/6)<1e-12));
    mm=m; mm.warmup=5;
    o=edl.simulate(mm,struct(),n,703,true);
    assert(all(abs(o.samples.both-1)<1e-12));
    mm=m; mm.events(2).value='2';
    o=edl.simulate(mm,struct(),n,703,true);
    assert(isequal([o.trace.time],[2 2 6]) && all(abs(o.samples.both-2/3)<1e-12));
    mm=m; mm.duration=5;
    o=edl.simulate(mm,struct(),n,703,true);
    assert(isequal([o.trace.time],[2 5]) && strcmp(o.trace(2).event,'end') && all(o.samples.both==0));
end
assert(isequal(base,rng));
%% Ten decimal ticks end at 1. The tenth tick must never update the state.
mm=m; mm.duration=1; mm.states.a=[0 9]; mm.metrics.count='a';
mm.events=mm.events(1); mm.events.value='0.1'; mm.events.enabled='1';
mm.events.set.a='a+1';
o=edl.simulate(mm,struct(),12,703,true);
assert(o.work==9*12 && all(abs(o.samples.count-4.5)<1e-12));
assert(strcmp(o.trace(end).event,'end') && isempty(fieldnames(o.diagnostics)));
%% The third 0.1 tick disables a simultaneous 0.3 timer by declaration order.
mm.events(1).enabled='a<3'; mm.events(2)=m.events(2);
mm.events(2).value='0.3'; mm.events(2).enabled='a<3';
o=edl.simulate(mm,struct(),12,703,true);
assert(o.work==3*12 && all(o.samples.both==0) && o.trace(3).after.a==3);
%% The measurement window retains unit mass when warm-up plus duration rounds.
mm.events=mm.events(1); mm.events.enabled='0'; mm.metrics.one='1';
mm.warmup=1e16; mm.duration=3;
o=edl.simulate(mm,struct(),2,703,true);
assert(all(o.samples.one==1) && o.trace(1).weight==1);
%% A timer disabled at time 2 and re-enabled at time 4 must fire at 9, not 5 or 7.
mm=m; mm.duration=10;
mm.events(1).value='2'; mm.events(1).enabled='a<2';
mm.events(1).set.a='a+1'; mm.states.a=[0 2];
mm.events(2).enabled='(a!=1)*(1-b)';
o=edl.simulate(mm,struct(),30,703,true);
assert(isequal([o.trace.time],[2 4 9 10]));
%% Independently integrate (1-exp(-2t))(1-exp(-5t)) from 0 to 6.
mm=m;
for i=1:2, mm.events(i).clock='rate'; end
o=edl.simulate(mm,struct(),10000,13,true);
assert(abs(o.steady.both-1)<1e-12);
reference=1-(1-exp(-12))/12-(1-exp(-30))/30+(1-exp(-42))/42;
assert(abs(o.exact.both-reference)<1e-12 && abs(mean(o.samples.both)-reference)<0.01);
assert(all(abs(sum(o.math.Q,2))<1e-12));
mm.events(1).set=struct('a','1','b','a');
mm.events(2).enabled='a*(1-b)';
o=edl.simulate(mm,struct(),1000,13,true);
assert(o.trace(1).after.a==1 && o.trace(1).after.b==0);
%% Competing exits into two absorbing classes have no unique invariant law.
cc=mm; cc.events(1).set=struct('a','1');
cc.events(1).enabled='(1-a)*(1-b)'; cc.events(2).enabled=cc.events(1).enabled;
cc.metrics=struct('left','a');
[window,steady]=edl.exact(cc,struct());
assert(isempty(fieldnames(steady)));
assert(abs(window.left-(2/7)*(1-(1-exp(-42))/42))<1e-12);
%% Verify that input sampling and trace collection are independent of one another.
m.metrics.first='a';
m.random=struct('delay',{{'uniform',1,3}}); m.events(1).value='delay';
o=edl.simulate(m,struct(),1000,703,true);
p=edl.simulate(m,struct(),1000,703,false);
assert(isequal(p.samples,o.samples) && std(o.samples.first)>0 && isempty(fieldnames(o.exact)));
%% Test periodicity and distinguish terminal reward from time average.
c=edl.model(struct('metrics',struct('uptime','state==0'),'matrix',[0 1;1 0],'steps',3));
o=edl.simulate(c,struct(),1000,703,true);
assert(all(o.samples.uptime==0) && isempty(fieldnames(o.steady)));
assert(max(abs(o.math.piSteady-[.5 .5]))<1e-12);
c.matrix={'1-l','l';.4,.6}; c.constants.l=.1; c.steps=24;
o=edl.simulate(c,struct(),1000,703,true);
assert(abs(o.exact.uptime-(.8+.2*.5^24))<1e-12);
%% Repeated matrix powers must preserve a constant reward at a strict threshold.
c.matrix=[.7 .3;.3 .7]; c.steps=100000; c.metrics.one='1';
[w,~,details]=edl.exact(c,struct());
assert(abs(w.one-1)<4*eps && abs(sum(details.piEnd)-1)<4*eps);
%% Error paths must restore the incoming random generator too.
mm.events(1).value='-1';
rejected=false;
try
    edl.simulate(mm,struct(),1000,703,true);
catch err
    rejected=strcmp(err.identifier,'EDL:Rate');
end
assert(rejected && isequal(base,rng));
for spec={{'normal',5,2},{'weibull',2,3},{'uniform',0,10},{'exp',6,0}}
    [~,d]=edl.sample(spec{1},20000);
    assert(abs(d.mean-d.expected)/d.theoretical_sd<0.05);
    assert(abs(d.sd-d.theoretical_sd)/d.theoretical_sd<0.05);
end
%% The concentrated Weibull standard deviation approaches scale*pi/(shape*sqrt(6)).
[~,d]=edl.sample({'weibull',1e10,1},250);
assert(abs(1e10*d.theoretical_sd-pi/sqrt(6))<1e-8);
%% A constant decimal sample has zero variance. The five-value reference uses t(4).
[ci,sd,h]=edl.interval(repmat(.8,10000,1),.95);
assert(all(ci==.8) && sd==0 && h==0);
[ci,sd,h]=edl.interval(1:5,.95);
assert(abs(ci(1)-3)<1e-13 && abs(sd-sqrt(2.5))<1e-13 && abs(h-1.96324316148)<1e-9);
ok=true;
end
%%@EDL:+edl/simulate.m
function out=simulate(m,x,n,seed,detail)
%% Simulate independent replications of a normalized model and a fixed decision.
%% All state indices in user expressions and traces are zero based.
%% For reproducibility, the incoming global RNG state is restored even on error.
if nargin<5, detail=true; end
validateattributes(n,{'numeric'},{'scalar','real','finite','integer','>=',1,'<=',1e6});
validateattributes(seed,{'numeric'},{'scalar','real','finite','integer','>=',0,'<',2^32});
n=double(n); seed=double(seed); x=edl.checkX(m,x);
prev=rng; restore=onCleanup(@() rng(prev)); %#ok<NASGU>
rng(seed,'twister');
keys=fieldnames(m.metrics); vars=fieldnames(m.random);
events=~isempty(m.events); markov=~isempty(m.matrix);
if isempty(keys), error('EDL:Metric','Define at least one metric.'); end
if markov && (events || ~isempty(vars))
    error('EDL:Mixed','DTMC transitions use fixed parameters or decision values only.');
end
if ~events && ~isempty(fieldnames(m.states))
    error('EDL:Mixed','State variables require event definitions.');
end
if n*(numel(keys)+numel(vars)+numel(m.events)+numel(fieldnames(m.states)))>1.5e7
    error('EDL:Size','Reduce replications or dimension for this model.');
end
env=m.constants; names=fieldnames(x);
for j=1:numel(names), env.(names{j})=x.(names{j}); end
diagData=struct(); initialInputs=struct();
for j=1:numel(vars)
    k=vars{j};
    if detail
        [v,info]=edl.sample(m.random.(k),n); diagData.(k)=info;
    else
        v=edl.sample(m.random.(k),n);
    end
    env.(k)=v; initialInputs.(k)=v(1);
end
if detail && isempty(vars) && (markov || (events && any(~strcmp({m.events.clock},'fixed'))))
    %% Diagnose the first source uniforms without consuming extra random draws.
    saved=rng;
    [~,info]=edl.sample({'uniform',0,1},n); diagData.uniform=info;
    rng(saved);
end
r=[];
if events, r=edl.simRules(m); end
[ref,steady,math]=edl.exact(m,x,r);
trace=struct([]); work=n;
if isfield(m,'callback')
    u=struct();
    for j=1:numel(vars),u.(vars{j})=env.(vars{j});end
    raw=m.callback(x,m.constants,u);
    assert(isstruct(raw)&&isscalar(raw),'Custom callback must return a scalar structure.');
    y=struct();
    for j=1:numel(keys),k=keys{j};y.(k)=column(raw.(k),n);end
elseif events
    [y,trace,work]=paths(m,r,env,n,detail,keys);
elseif markov
    [y,trace,work]=chain(m,math,n,detail,keys);
else
    y=struct();
    for j=1:numel(keys)
        key=keys{j};
        if isempty(vars), v=ref.(key); else, v=edl.expr(m.metrics.(key),env); end
        y.(key)=column(v,n);
    end
end
out=struct('samples',y,'exact',ref,'steady',steady,'math',math,...
    'trace',trace,'diagnostics',diagData,'work',work,'seed',seed,'n',n,...
    'firstInputs',initialInputs);
end

function [y,trace,work]=chain(m,math,n,detail,keys)
%% Propagate the state by conditional inverse CDF, without a toolbox.
P=math.P; ns=size(P,1); cdf=cumsum(P,2);
work=m.steps*n;
if work*ns>3e8
    error('EDL:Size','Reduce replications, chain length or number of states.');
end
idx=repmat(m.initial+1,n,1);
trace=struct([]); p=math.pi0;
for j=1:m.steps
    old=idx(1)-1;
    u=rand(n,1); next=ones(n,1);
    for k=1:ns-1
        next=next+double(u>=cdf(idx,k));
    end
    idx=next;
    if detail && (j<=499 || j==m.steps)
        if j==m.steps, p=math.piEnd; else, p=p*P; p=p/sum(p); end
        empirical=accumarray(idx,1,[ns 1])'/n;
        item=struct('time',j,'step',j,'event','transition','before',struct('state',old),...
            'after',struct('state',idx(1)-1),'exact',p,'simulation',empirical);
        if isempty(trace), trace=item; else, trace(end+1)=item; end %#ok<AGROW>
    end
end
y=struct();
for j=1:numel(keys), y.(keys{j})=math.R(idx,j); end
end

function [y,trace,work]=paths(m,r,env,n,detail,keys)
%% GSMP. Fixed and Weibull clocks retain their absolute deadlines
%% while enabled, reset after firing, and are discarded on disablement.
%% Exponential clocks redraw at each transition by memorylessness.
%% Ties follow declaration order with re-evaluation before another firing.
%% The interval is half-open: a clock at the horizon does not update the state.
s=fieldnames(m.states);
for i=1:numel(s)
    b=m.states.(s{i});
    env.(s{i})=repmat(double(b(1)),n,1);
end
f=cell(size(keys)); y=struct();
for i=1:numel(keys)
    f{i}=edl.expr(m.metrics.(keys{i}));
    y.(keys{i})=zeros(n,1);
end
nr=numel(r); w=m.warmup; T=m.duration; horizon=w+T;
deadlines=inf(n,nr); t=zeros(n,1); work=0; trace=struct([]);
fixed=strcmp({r.clock},'fixed'); fixedIds=find(fixed);
if ~isempty(fixedIds)
    %% Carry the rounding error of each fixed schedule across repeated firings.
    drift=zeros(n,nr); carry=zeros(n,1);
end
for iteration=1:50000
    if iteration*n*nr>2e8
        error('EDL:Work','Clock work budget exceeded. Reduce the horizon, event count or replications.');
    end
    active=t<horizon;
    for j=1:nr
        e=r(j);
        on=active & (column(edl.expr(e.enabled,env),n)>0);
        if strcmp(e.clock,'rate')
            rates=zeros(n,1);
            if any(on)
                rates(on)=edl.expr(e.value,subset(env,on));
                if any(rates<0) || any(~isfinite(rates))
                    error('EDL:Rate','Invalid rate for event %s.',e.name);
                end
            end
            %% One innovation per path, including disabled paths, aligns random
            %% numbers across alternative decisions with unchanged event order.
            innovation=-log(max(realmin,rand(n,1)));
            deadlines(:,j)=inf;
            on=rates>0;
            deadlines(on,j)=t(on)+innovation(on)./rates(on);
            if any(deadlines(on,j)<=t(on))
                error('EDL:Clock','Waiting time below clock resolution. Rescale event %s.',e.name);
            end
        else
            deadlines(~on,j)=inf;
            reset=on & isinf(deadlines(:,j));
            if strcmp(e.clock,'weibull')
                factor=(-log(max(realmin,rand(n,1)))).^(1/e.shape);
            else
                factor=ones(n,1);
            end
            if any(reset)
                delay=factor(reset).*edl.expr(e.value,subset(env,reset));
                if any(delay<=0) || any(~isfinite(delay))
                    error('EDL:Delay','Event %s requires a finite positive delay.',e.name);
                end
                if fixed(j)
                    delay=delay-carry(reset);
                end
                deadlines(reset,j)=t(reset)+delay;
                if any(deadlines(reset,j)<=t(reset))
                    error('EDL:Clock','Delay below clock resolution. Rescale event %s.',e.name);
                end
                if fixed(j)
                    drift(reset,j)=(deadlines(reset,j)-t(reset))-delay;
                end
            end
        end
    end
    [h,win]=min(deadlines,[],2);
    h=min(h,horizon);
    if ~isempty(fixedIds)
        %% Decimal schedules can agree mathematically yet differ by one ULP.
        %% Snap only fixed timers and keep declaration order for simultaneous events.
        timed=reshape(fixed(win),n,1) & active;
        h(timed & horizon-h<=eps(horizon))=horizon;
        if numel(fixedIds)>1
            gap=eps(h);
            for j=fixedIds
                tied=timed & h<horizon & deadlines(:,j)-h<=gap;
                win(tied)=min(win(tied),j);
                deadlines(tied,j)=h(tied);
            end
        end
        carry=drift((1:n)'+(win-1)*n);
    end
    %% Use the specified duration at the final endpoint even when w+T rounds.
    elapsed=max(0,h-w); elapsed(h==horizon)=T;
    weight=max(0,elapsed-max(0,t-w))/T;
    weight(~active)=0;
    for i=1:numel(keys)
        k=keys{i};
        y.(k)=y.(k)+weight.*column(edl.expr(f{i},env),n);
    end
    fire=h<horizon;
    record=detail && active(1) && numel(trace)<200;
    if record
        name='end';
        if fire(1), name=r(win(1)).name; end
        item=struct('time',h(1),'start',t(1),'event',name,...
            'before',firstState(env,s),'after',struct(),'clocks',max(0,deadlines(1,:)-t(1)),...
            'weight',weight(1));
    end
    t=h; work=work+sum(fire);
    for j=1:nr
        hit=fire & (win==j);
        if ~any(hit), continue; end
        deadlines(hit,j)=inf;
        %% Event masks are disjoint. Preserve all original values for assignments.
        old=subset(env,hit);
        for i=1:numel(r(j).targets)
            k=r(j).targets{i};
            value=edl.expr(r(j).set.(k),old);
            b=m.states.(k);
            if any(~isfinite(value)) || any(value<0) || any(value>b(2))
                error('EDL:State','Event %s leaves state %s outside its bounds.',r(j).name,k);
            end
            updated=env.(k); updated(hit)=value; env.(k)=updated;
        end
    end
    if record
        item.after=firstState(env,s);
        if isempty(trace), trace=item; else, trace(end+1)=item; end %#ok<AGROW>
    end
    if ~any(fire)
        for i=1:numel(keys)
            if any(~isfinite(y.(keys{i})))
                error('EDL:Metric','Time average overflow. Rescale metric %s.',keys{i});
            end
        end
        return
    end
end
error('EDL:Work','Event iteration budget exceeded. Check event rates, delays and horizon.');
end

function d=subset(env,mask)
if all(mask), d=env; return; end
d=env; names=fieldnames(env);
for j=1:numel(names)
    k=names{j}; z=env.(k);
    if ~isscalar(z), d.(k)=z(mask); end
end
end

function d=firstState(env,s)
d=struct();
for k=1:numel(s)
    value=env.(s{k}); d.(s{k})=value(1);
end
end

function v=column(v,n)
if ~(isnumeric(v)||islogical(v)) || ~isreal(v) || any(~isfinite(v(:)))
    error('EDL:Value','Require finite real-valued expressions.');
end
if isscalar(v)
    v=repmat(double(v),n,1);
elseif isvector(v) && numel(v)==n
    v=double(v(:));
else
    error('EDL:Size','Expected one value per replication.');
end
end
%%@EDL:+edl/solve.m
function o=solve(src,action)
%% A single entry point for evaluation, search, scenario comparison and robustness.
if nargin<1,src=1;end
if nargin<2,action='optimize';end
m=edl.model(src); t=tic;
if strcmp(action,'compare'),o=edl.compare(m);return;end
if strcmp(action,'noise'),o=edl.noise(m);return;end
o=struct('model',m,'action',action,'version',version,'search',struct(),'candidate',struct());
switch action
    case 'optimize'
        [candidate,info]=edl.optimize(m);
        x=candidate.x;o.search=info;o.candidate=candidate;
    case 'evaluate'
        x=m.baseline;
    otherwise,error('EDL:Action','Use optimize, evaluate, noise or compare.');
end
%% For adaptive plans use a separate pilot, then a fresh fixed-size sample.
isRandom=~isempty(m.events)||~isempty(m.matrix)||~isempty(fieldnames(m.random));
n=m.runs;
pilot=struct('looks',[],'reason','fixed','metric',m.stopping.metric,'work',0);
if isRandom && strcmp(m.stopping.mode,'sequential')
    [n,pilot]=plan(m,x);
end
r=edl.evaluate(m,x,n,mod(m.seed+1,2^32),true);
w=r.intervals.(m.stopping.metric);
pilot.finalHalfWidth=(w(3)-w(2))/2;
pilot.precisionMet=pilot.finalHalfWidth<=m.precision;
pilot.degenerate=isRandom&&pilot.finalHalfWidth==0;
if pilot.degenerate,pilot.precisionMet=false;end
o.pilot=pilot; o.result=r;o.feasible=r.feasible;o.certified=false;
if strcmp(action,'optimize')
    o.feasible=r.feasible&&candidate.feasible;
    o.certified=o.feasible&&info.certified;
    o.status=info.status;
    if candidate.feasible && ~r.feasible
        o.status='Independent confirmation failed. Do not use this candidate.';
    elseif o.feasible && ~r.analytic
        o.status='Constraints met on both samples. Global optimality and future performance are not guaranteed.';
    end
else
    o.status='Fixed decision. No search performed.';
end
if strcmp(action,'optimize')&&isfield(m,'labStudy')
    spec=m.labStudy;
    shape=edl.cornerStudy(spec.names,spec.coef,spec.sense,reshape(spec.A,numel(spec.b),2),spec.ops,...
        spec.b,spec.lb,spec.ub,spec.plan,spec.altB);
    if shape.feasible&&shape.bounded&&abs(shape.bestScore-o.result.objective)<=1e-6*max(1,abs(shape.bestScore))
        o.corners=shape;
    end
end
o.seconds=toc(t);
end

function [n,p]=plan(m,x)
%% Predeclare the looks, split alpha, and avoid reusing pilot observations.
s=m.stopping; looks=unique([s.batch:s.batch:s.maxRuns s.maxRuns]);
level=1-(1-m.confidence)/numel(looks);
p=struct('looks',[],'reason','pilot cap','metric',s.metric,'work',0,'level',level,...
    'method','Bonferroni t (approximate)','seeds',[]);
v=zeros(s.maxRuns,1);prev=0;
for i=1:numel(looks)
    n=looks(i); seed=mod(m.seed+1000+i,2^32);
    a=edl.simulate(m,x,n-prev,seed,false);p.work=p.work+a.work;
    p.seeds(end+1)=seed;v(prev+1:n)=a.samples.(s.metric); prev=n;
    [~,sd,h]=edl.interval(v(1:n),level);
    if ~isempty(s.range)
        assert(all(v(1:n)>=s.range(1)&v(1:n)<=s.range(2)),'Pilot observations violate declared bounds.');
        p.method='Bonferroni Hoeffding';
        h=(s.range(2)-s.range(1))*sqrt(log(2/(1-level))/(2*n));
    end
    p.looks(end+1,:)=[n mean(v(1:n)) h];
    if h<=m.precision && (sd>0||~isempty(s.range))
        p.reason='pilot precision reached';break;
    end
end
end
%%@EDL:+edl/sweep.m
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
%%@EDL:+edl/uiTests.m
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
%%@EDL:+edl/writeText.m
function writeText(path,content)
%% Write UTF-8 independently of system locale.
if isstring(content)&&isscalar(content)&&~ismissing(content),content=char(content);end
assert(ischar(content)&&(isrow(content)||isempty(content)),'Expected one text value.');
b=unicode2native(content,'UTF-8');
fid=fopen(path,'wb');assert(fid>=0,'Cannot open file for writing.');
try
    assert(fwrite(fid,b,'uint8')==numel(b),'Incomplete write.');
catch ex
    fclose(fid);rethrow(ex);
end
assert(fclose(fid)==0,'Cannot finish writing the file.');
end
%%@EDL:Course_AR.md
# خريطة المقرر وأدلة التحقق

**مشروع مقرر EE703**  
جامعة الملك عبدالعزيز، كلية الهندسة، قسم الهندسة الكهربائية وهندسة الحاسبات  
الفصل الدراسي الأول من العام الدراسي 2026–2027

**إعداد الطالب** حامد محمد العنزي · **الرقم الجامعي** `2500012`  
**أستاذ المقرر** البروفيسور عبدالله أبو صرة · [Google Scholar](https://scholar.google.com/citations?user=jSlvI8YAAAAJ&hl=en)

**EE703 — Modeling, Simulation and Optimization of ECE Systems**  
King Abdulaziz University · Faculty of Engineering · Department of Electrical and Computer Engineering  
First semester of the 2026–2027 academic year

**Student** Hamed Mohammed Alanazi · **Student ID** `2500012`  
**Course instructor** Dr. Abdullah Abusorrah · [Google Scholar](https://scholar.google.com/citations?user=jSlvI8YAAAAJ&hl=en)

تربط هذه الخريطة نطاق المقرر في الصفحة الأولى من خطة EE703 بأنشطة الأسابيع في الصفحة الثانية. المعيار هنا ما يمكن للطالب تنفيذه وتفسيره. الامتحانان في الأسبوعين 7 و13 يبقيان تقييمين مستقلين.

| الأسبوع | التطبيق | دليل يراجع قبل الدفاع عن القرار |
|---|---|---|
| 1 | صياغة القانون والحدود والمدخلات والقرارات والوحدات | تبويب التحقق يعرض الصياغة من المعادلات الفعلية. راجع اتساق الأبعاد وحدود التعميم بنفسك. |
| 2 | توليد العينات ومقارنة التوزيع النظري بالتجريبي | راجع المتوسط والانحراف وفرق دالة التوزيع وإحصاء كولموغوروف وقيمة الاحتمال التقريبية والارتباط المتأخر. لا يثبت اختبار واحد جودة المولد. |
| 3 | مونت كارلو في الطاقة والمخزون | افحص فاصل الثقة وحجم العينة والزمن. نقاط التقارب بادئات عينة مشتركة وليست تجارب مستقلة. |
| 4 | سلسلة زمن متقطع وسلسلة زمن مستمر | قارن الاحتمالات النظرية والتجريبية. فرّق بين احتمال التشغيل النهائي ومتوسط التشغيل عبر الوقت. |
| 5 | محاكاة الأحداث المتقطعة | احسب المسار اليدوي أدناه، ثم افحص القائمة الزمنية والحالتين قبل الحدث وبعده. |
| 6 | تمثيل العمليات شبه الماركوفيّة المعممة | افحص النموذج 13. وثّق فضاء الحالات والأحداث وشروط التفعيل والساعات والانتقالات وقواعد إعادة الضبط. |
| 8 | الإحماء والطول والتكرار والتوقف | قارن نوافذ القياس ونتيجة العينة المستقلة مع دقة التجربة التخطيطية. لا تجعل الإحماء يغيّر السؤال دون توثيق. |
| 9 | تصنيف المجال والهدف والقيود | افحص مؤشرات البنية والحدود والهوامش. يمكن أن تكون قيود المعادلات خطية حتى لو كان الهدف تربيعيًا. |
| 10 | مقارنة طرق حتمية | نماذج 05 و10 و11. قارن الحل بالاشتقاق اليدوي، وأعد تجربة 05 بطريقتي de وhybrid بميزانية متساوية. |
| 11 | أمثلية عشوائية | قارن التكلفة الاستقرارية بالعينات المقترنة في ECG_Week11. ثم استخدم ضوضاء البحث في نموذج المخزون لمعرفة استقرار ترتيب الحلول. |
| 12 | القرار المتكامل | حل ECG_Week12 ثم غيّر افتراضًا واحدًا في نموذج 01. وثّق سبب اختلاف أفق القرار، وادعم النتيجة بالتحليل الإحصائي والحساسية. |

## تتبّع يدوي يمكن فحصه

افترض ساعتين مستقلتين مؤقتتَين بزمن ثابت 2 و5، وكل منهما تتوقف بعد وقوع حدثها. البداية عند (0،0). عند الزمن 2 تصبح الحالة (1،0) ويتبقى للثانية 3. عند الزمن 5 تصبح (1،1). حتى الزمن 6 قضى النظام وحدة واحدة في هذه الحالة، فيكون متوسط حاصل ضرب المؤشرين 1/6. إذا بدأ القياس بعد إحماء 5 واستمر وحدة واحدة أصبح المتوسط 1. اختبارات `edl.simTests` تفحص الحالتين، بما فيهما خطأ إعادة ضبط الساعة الثانية.

## تحقق تحليلي مستقل

في مسألة الحمل ذات التكلفة التربيعية، الطلب 100 والأسعار الحدّية موجبة عند الحل. عند الحد النشط يكون y مساوياً 100 ناقص x. مشتقة التكلفة المختزلة 6x−400. جذرها 200/3 ومشتقتها الثانية 6 موجبة. افحص المصفوفة الهسية وشروط المثالية في `o.search.theory` وقارن الناتج العددي. في نموذج الشحن لا تخلط بين الاستيفاء والتنبؤ التجريبي ببديل غير مقاس.

## أساس النقل

- [المستودع](https://github.com/DrHMAlanazi/ee703-output) وملفات المحرك والحالات والتجارب والشحن. أُعيدت كتابة الحسابات في MATLAB. أدوات الحل والتوقيت وسلاسل الأرقام وواجهة الاستخدام قد تختلف عن تطبيق الويب.
- تقرير الأسبوع 11 عن تقليل تكلفة إصلاح ثلاثة أجهزة، وتقرير الأسبوع 12 عن التوافر خلال 24 ساعة وفي الاستقرار. استخدمنا الإعدادات والأهداف والتكرارات، وأُعيدت الحسابات دون نسخ نتائج المحاكاة السابقة.
- أُدرجت نسخة مكيّفة من دراسة ECG_Sensitivity السابقة مع عزل المتغيرات والرسوم ومجلد المخرجات عن عمل المستخدم.
- أمثلة المجال تعليمية. تقويم الملاءمة الواقعية يحتاج معايرة بالبيانات وفحوصًا مستقلة. لا يوجد تقييم نهائي آلي أو ضمان بأن كل نظام يمكن تمثيله بدقة.

إصدارات ملفات المصدر عند المطابقة

```
engine.py   2f28eca2f109fb854a823bbf54071897377e63dd
cases.json   9ad14bafcd30e09c87ce0a820b0bb4ea10118d96
experiments.py   f39c28416ae863cab878586ed0d34cb8e92a9995
charging.js   cf378997394784ba4c58aee8923217322794ea51
README.md   4cc7d024bb37efd3ec8f449ac90aded196f97914
```
%%@EDL:CustomODE.m
function o=CustomODE()
%% Example of a trusted, user-defined MATLAB model. No code is executed from JSON.
%% Select the largest whole-kilohm resistor achieving a terminal voltage target.
m.title='RC charging / external ODE';
m.description='Maximize resistance subject to a minimum terminal voltage.';
m.laws='dV/dt = (Vs - V)/(R C),   V(0) = 0.';
m.units='R in kOhm, C in farads, time in seconds, voltage in volts.';
m.assumptions='Ideal source, ideal linear components, no leakage.';
m.variables.R={1,20,'int'};m.constants=struct('Vs',5,'C',1e-4,'T',1);
m.metrics.voltage='voltage';m.objective='R';m.sense='max';
m.objective2='voltage';m.sense2='max';m.threshold=4;
m.callback=@circuit;
o=edl.solve(m);
limit=-m.constants.T/(1000*m.constants.C*log(1-m.threshold/m.constants.Vs));
assert(o.feasible && o.result.x.R==floor(limit));
fprintf('RC: %g kOhm, %.7g V, continuous upper limit %.7g kOhm.\n',o.result.x.R,o.result.metrics.voltage,limit);
end
function y=circuit(x,c,u)
%% x is the scalar decision struct, c the constants, u the sampled input columns.
%% Use elementwise operations if u contains random input vectors.
opts=odeset('RelTol',1e-9,'AbsTol',1e-11);
[~,v]=ode45(@(~,state)(c.Vs-state)/(1000*x.R*c.C),[0 c.T],0,opts);
y.voltage=v(end);
end
%%@EDL:ECG_Sensitivity.m
function [outDir,figs]=ECG_Sensitivity(parent)
%% EE703 | ECG maintenance sensitivity and exact staffing decisions
%% Self-contained MATLAB function (R2022b or newer recommended; base MATLAB only).
%% Read-only model source:
%% https://github.com/DrHMAlanazi/ee703-output/blob/main/cases.json
%% Source blob SHA: 9ad14bafcd30e09c87ce0a820b0bb4ea10118d96
%% Assumptions: identical independent exponential operating lifetimes and
%% repair durations; one technician per repair; shared repair pool.
%% B = mean operating time before failure (hours); R = active repair time (hours).
%% D = total devices; k = technicians; d = number of failed devices.
%% Availability = expected fraction of functioning devices, NOT P(all working).
%% Outputs are saved locally in a new folder returned as outDir; no repository writes.

%% Project edition preserves caller variables and existing figures.
D = 3; B = 8; R = 2; target = 0.80; T = 24;
kList = 1:D;
if nargin==0,parent=pwd;end
assert(isfolder(parent),'Select a valid folder.');
outDir = tempname(parent);
if ~isfolder(outDir), mkdir(outDir); end
colors = [0.13 0.32 0.56; 0.06 0.56 0.43; 0.88 0.43 0.14];
%% Figure defaults are scoped below to avoid modifying the session.

%% 1. Exact long-run solution, independent generator check, finite-horizon average
baseline = zeros(D,8);
for k = kList
    [A,p,queue] = steady(D,k,B,R);
    Q = generator(D,k,B,R);
    M = Q'; M(end,:) = 1;
    rhs = zeros(D+1,1); rhs(end) = 1;
    pCheck = M\rhs;
    assert(norm(pCheck-p(:),1)<1e-10,'Stationary solution mismatch.');
    assert(norm(p*Q,inf)<1e-10,'Stationary balance failed.');
    [avg24,end24] = transient(D,k,B,R,T);
    rMax = B*rhoLimit(D,k,target);
    bMin = R/rhoLimit(D,k,target);
    baseline(k,:) = [k,100*A,100*avg24,100*end24,queue,rMax,bMin,60*(R-rMax)];
end
tbl = array2table(baseline,'VariableNames',{'Technicians','Asteady_pct',...
    'Aavg24_pct','Aend24_pct','MeanQueue','MaxMTTR_h','MinMTBF_h','RepairReduction_min'});
disp(tbl);
writetable(tbl,fullfile(outDir,'baseline.csv'));

%% Independent check on the known three-device, two-technician polynomial.
%% rho = R/B; weights = [1, 3*rho, 3*rho^2, 1.5*rho^3].
%% A = (1 + 2*rho + rho^2)/(1 + 3*rho + 3*rho^2 + 1.5*rho^3).
%% At A=0.8, solve 6*rho^3 + 7*rho^2 + 2*rho - 1 = 0.
rootsCheck = roots([6 7 2 -1]);
rhoRoot = real(rootsCheck(abs(imag(rootsCheck))<1e-10 & real(rootsCheck)>0));
rhoStar = rhoLimit(D,2,target);
assert(numel(rhoRoot)==1 && abs(rhoRoot-rhoStar)<1e-10);
Rstar = B*rhoStar; Bstar = R/rhoStar;
assert(abs(steady(D,2,B,Rstar)-target)<1e-10);
assert(minStaff(D,B,R,target)==3);
assert(minStaff(D,B,0.99*Rstar,target)==2);
assert(minStaff(D,B,R,0.81)==0);
fprintf('\nMax MTTR with 2 techs = %.10f h (%.8f min)\n',Rstar,Rstar*60);
fprintf('Required reduction = %.8f min (%.6f %%)\n',60*(R-Rstar),100*(R-Rstar)/R);
fprintf('Min MTBF with 2 techs = %.10f h\n',Bstar);
fprintf('Minimum staffing: steady = %d; first 24h = %d\n',...
    minStaff(D,B,R,target),find(baseline(:,3)>=100*target,1));

%% 2. Local sensitivity: derivative with respect to log(R/B) = -Var(d)/D.
[A0,p0] = steady(D,2,B,R);
d = 0:D; vd = sum(p0.*d.^2)-sum(p0.*d)^2;
dAdR = -vd/(D*R); dAdB = vd/(D*B);
fprintf('At baseline k=2: dA/dMTTR = %.8f /h; dA/dMTBF = %.8f /h\n',dAdR,dAdB);
fprintf('A with R=1.90 h, B=8 h: %.6f %%\n',100*steady(D,2,B,1.9));
fprintf('A with R=1.80 h, B=8 h: %.6f %%\n',100*steady(D,2,B,1.8));

%% 3. One-variable sensitivity ranges (chosen for exploration, not new observations).
Rgrid = linspace(0.1,4,200);
Bgrid = linspace(4,16,200);
tGrid = linspace(0,T,121);
A_R = zeros(D,numel(Rgrid)); A_B = zeros(D,numel(Bgrid));
A_t = zeros(D,numel(tGrid));
for k = kList
    A_R(k,:) = arrayfun(@(x) steady(D,k,B,x),Rgrid);
    A_B(k,:) = arrayfun(@(x) steady(D,k,x,R),Bgrid);
    for j = 1:numel(tGrid)
        [~,A_t(k,j)] = transient(D,k,B,R,tGrid(j));
    end
end
fig1 = figure('Color','w','defaultAxesFontSize',11,'defaultLineLineWidth',1.8,'Position',[50 50 1300 850]);
tiledlayout(2,2,'TileSpacing','compact','Padding','compact');
nexttile; hold on; grid on;
for k=kList, plot(Rgrid,100*A_R(k,:),'Color',colors(k,:)); end
yline(100*target,'k--','Target'); xline(R,'k:','Original');
plot(Rstar,100*target,'o','Color',colors(2,:),'MarkerFaceColor',colors(2,:));
xlabel('MTTR (h)'); ylabel('Steady availability (%)'); title('A | Repair time sensitivity');
legend('1 technician','2 technicians','3 technicians','Location','southwest');
nexttile; hold on; grid on;
for k=kList, plot(Bgrid,100*A_B(k,:),'Color',colors(k,:)); end
yline(100*target,'k--','Target'); xline(B,'k:','Original');
plot(Bstar,100*target,'o','Color',colors(2,:),'MarkerFaceColor',colors(2,:));
xlabel('MTBF (h)'); ylabel('Steady availability (%)'); title('B | Operating lifetime sensitivity');
nexttile; hold on; grid on;
for k=kList, plot(tGrid,100*A_t(k,:),'Color',colors(k,:)); end
yline(100*target,'k--','Target');
xlabel('Elapsed time (h)'); ylabel('Instantaneous expected availability (%)');
title('C | All devices initially up');
nexttile;
hold on; grid on;
for k=kList, plot([k k],baseline(k,2:3),'Color',[.7 .75 .78],'HandleVisibility','off'); end
plot(kList-.025,baseline(:,2),'o','Color',colors(1,:),'MarkerFaceColor',colors(1,:));
plot(kList+.025,baseline(:,3),'o','Color',colors(2,:),'MarkerFaceColor',colors(2,:));
yline(100*target,'k--','Target'); ylim([70 86]); xlim([.7 3.3]); xticks(kList);
xlabel('Technicians'); ylabel('Availability (%)');
title('D | Steady state versus first 24 h average');
legend('Steady state','First 24 h','Location','northwest');
sgtitle('ECG maintenance | Availability sensitivity','FontWeight','bold');
savefig(fig1,fullfile(outDir,'01_availability.fig'));
%% Render directly from the model when the web client cannot provide a graphics context.
cloud=isfolder('/MATLAB Drive') && usejava('jvm');
pdfPath=fullfile(outDir,'ECG_sensitivity_figures.pdf');
png1=fullfile(outDir,'01_availability.png');
if ~cloud
    try
        exportgraphics(fig1,png1,'Resolution',200);
        exportgraphics(fig1,pdfPath,'ContentType','vector');
    catch err
        if ~usejava('jvm'), rethrow(err); end
        warning('ECG:Export','Using software rendering. %s',err.message);
        cloud=true;
    end
end
if cloud
    renderPage(png1,1,colors,{Rgrid,Bgrid,tGrid,kList},...
        {100*A_R,100*A_B,100*A_t,baseline(:,2:3)'},B,R,target,Rstar,Bstar);
end

%% 4. Decision boundaries: maximum MTTR by target and fleet size.
targets = [0.70 0.75 0.80 0.85 0.90 0.95 0.99];
targetTable = zeros(numel(targets),D+1); targetTable(:,1) = 100*targets(:);
for k=kList
    targetTable(:,k+1) = B*arrayfun(@(a) rhoLimit(D,k,a),targets(:));
end
targetTbl = array2table(targetTable,'VariableNames',{'Target_pct','MTTR_k1_h','MTTR_k2_h','MTTR_k3_h'});
disp(targetTbl); writetable(targetTbl,fullfile(outDir,'target_limits.csv'));

fleet = 1:20; maxK = 5;
fleetA = zeros(numel(fleet),maxK); fleetR = fleetA;
for i=1:numel(fleet)
    for k=1:maxK
        fleetA(i,k) = steady(fleet(i),k,B,R);
        fleetR(i,k) = B*rhoLimit(fleet(i),k,target);
    end
end
fleetTbl = array2table([fleet(:) 100*fleetA fleetR], 'VariableNames',...
 {'Devices','A_k1_pct','A_k2_pct','A_k3_pct','A_k4_pct','A_k5_pct',...
 'Rmax_k1_h','Rmax_k2_h','Rmax_k3_h','Rmax_k4_h','Rmax_k5_h'});
disp(fleetTbl); writetable(fleetTbl,fullfile(outDir,'fleet_limits.csv'));

%% 5. Decision map: no feasible staffing when MTBF/(MTBF+MTTR) < target.
%% Precompute a monotone staffing threshold for each device count and k.
Rmap = linspace(0.1,2.6,251); Kmap = zeros(numel(fleet),numel(Rmap));
for i=1:numel(fleet)
    n = fleet(i);
    limits = B*arrayfun(@(k) rhoLimit(n,k,target),1:n);
    for j=1:numel(Rmap)
        if Rmap(j)>=B*(1/target-1)-1e-12
            Kmap(i,j) = minStaff(n,B,Rmap(j),target);
        else
            k = find(Rmap(j)<=limits,1,'first');
            if ~isempty(k), Kmap(i,j)=k; end
        end
    end
end
aGrid = linspace(.65,.98,160);
fig2 = figure('Color','w','defaultAxesFontSize',11,'defaultLineLineWidth',1.8,'Position',[50 50 1300 850]);
tiledlayout(2,2,'TileSpacing','compact','Padding','compact');
nexttile; hold on; grid on;
limitsA=zeros(D,numel(aGrid));
for k=kList
    limitsA(k,:)=B*arrayfun(@(a) rhoLimit(D,k,a),aGrid);
    plot(100*aGrid,limitsA(k,:),'Color',colors(k,:));
end
xline(100*target,'k--'); yline(R,'k:');
xlabel('Required availability (%)'); ylabel('Maximum MTTR (h)');
title('E | Target versus repair-time limit');
legend('1 technician','2 technicians','3 technicians','Location','northeast');
nexttile; hold on; grid on;
extraColors = [colors; .48 .29 .68; .35 .37 .40];
for k=1:maxK
    plot(fleet,fleetR(:,k),'-o','Color',extraColors(k,:),'MarkerSize',3);
end
yline(R,'k:'); xlabel('ECG devices'); ylabel('Maximum MTTR (h)');
title('F | Fleet size at 80% target'); xticks(2:2:20);
legend('k=1','k=2','k=3','k=4','k=5','Location','southwest');
nexttile; hold on; grid on;
bPlot = linspace(4,16,200);
limitsB=zeros(D,numel(bPlot));
for k=kList
    limitsB(k,:)=bPlot*rhoLimit(D,k,target);
    plot(bPlot,limitsB(k,:),'Color',colors(k,:));
end
plot(B,R,'kp','MarkerFaceColor','k','MarkerSize',10);
plot(B,Rstar,'o','Color',colors(2,:),'MarkerFaceColor',colors(2,:));
xlabel('MTBF (h)'); ylabel('MTTR (h)'); title('G | Feasible below each staffing line');
legend('1 technician','2 technicians','3 technicians','Original','2-tech boundary','Location','northwest');
nexttile;
imagesc(Rmap,fleet,Kmap); axis xy;
cmap = [.82 .82 .82; parula(max(fleet))]; colormap(gca,cmap);
clim([-.5 max(fleet)+.5]); cb=colorbar; cb.Ticks=[0 1 5 10 15 20];
cb.TickLabels={'Infeasible','1','5','10','15','20'}; cb.Label.String='Minimum technicians';
hold on; plot(R,D,'kp','MarkerFaceColor','w','MarkerSize',11);
xlabel('MTTR (h), at MTBF = 8 h'); ylabel('ECG devices');
title('H | Minimum feasible staffing (80%)');
sgtitle('ECG maintenance | Staffing decision boundaries','FontWeight','bold');
savefig(fig2,fullfile(outDir,'02_decisions.fig'));
png2=fullfile(outDir,'02_decisions.png');
if ~cloud
    try
        exportgraphics(fig2,png2,'Resolution',200);
        exportgraphics(fig2,pdfPath,'ContentType','vector','Append',true);
    catch err
        if ~usejava('jvm'), rethrow(err); end
        warning('ECG:Export','Using software rendering. %s',err.message);
        cloud=true;
    end
end
if cloud
    renderPage(png2,2,extraColors,{100*aGrid,fleet,bPlot,Rmap},...
        {limitsA,fleetR',limitsB,Kmap},B,R,target,Rstar,Bstar);
    imagePDF(pdfPath,{png1,png2});
end
figs=[fig1 fig2];
fprintf('\nAll results saved to %s\n',outDir);

%% Local functions
end

function [A,p,Lq] = steady(D,k,B,R)
    assert(D>=1 && D==fix(D) && k>=1 && k==fix(k) && B>0 && R>=0);
    d=0:D; k=min(k,D);
    if R==0
        p=[1 zeros(1,D)]; A=1; Lq=0; return;
    end
    %% Log-domain recurrence avoids factorial overflow for larger fleets.
    logw=zeros(1,D+1);
    for j=1:D
        logw(j+1)=logw(j)+log(D-j+1)+log(R/B)-log(min(j,k));
    end
    w=exp(logw-max(logw)); p=w/sum(w);
    A=sum(p.*(1-d/D)); Lq=sum(p.*max(0,d-k));
end

function Q = generator(D,k,B,R)
    assert(R>0 && B>0);
    Q=zeros(D+1);
    for d=0:D
        i=d+1;
        if d<D, Q(i,i+1)=(D-d)/B; end
        if d>0, Q(i,i-1)=min(k,d)/R; end
        Q(i,i)=-sum(Q(i,:));
    end
end

function [avg,Aend] = transient(D,k,B,R,T)
    %% Exact integrated reward, avoiding inverse of singular generator.
    if T==0, avg=1; Aend=1; return; end
    Q=generator(D,k,B,R); reward=(1-(0:D)'/D);
    H=[Q reward; zeros(1,D+2)];
    E=expm(H*T);
    avg=E(1,end)/T;
    P=expm(Q*T); Aend=P(1,:)*reward;
end

function r = rhoLimit(D,k,a)
    %% Maximum R/B compatible with steady availability >= a.
    assert(a>0 && a<1);
    cap=1/a-1;
    if k>=D, r=cap; return; end
    lo=0; hi=cap;
    for i=1:80
        mid=(lo+hi)/2;
        if steady(D,k,1,mid)>=a, lo=mid; else, hi=mid; end
    end
    r=lo;
end

function kmin = minStaff(D,B,R,a)
    %% 0 is infeasible; a fleet cannot benefit from more than D technicians.
    rho=R/B; cap=1/a-1;
    if rho>cap+8*eps(max(1,cap)), kmin=0; return; end
    %% At the unlimited-repair ceiling, k<D is strictly insufficient
    %% (positive probability of a waiting job), even when rounding hides it.
    if abs(rho-cap)<=8*eps(max(1,cap)), kmin=D; return; end
    kmin=0;
    for k=1:D
        if rho<=rhoLimit(D,k,a), kmin=k; return; end
    end
end

function renderPage(path,page,colors,xx,yy,B,R,target,Rstar,Bstar)
%% Offscreen rendering uses the same arrays as the editable figures.
W=2400; H=1540; im=java.awt.image.BufferedImage(W,H,1);
g=im.createGraphics(); release=onCleanup(@() g.dispose());
g.setRenderingHint(java.awt.RenderingHints.KEY_ANTIALIASING,java.awt.RenderingHints.VALUE_ANTIALIAS_ON);
ink=[.09 .18 .28]; muted=[.28 .36 .44]; gridColor=[.87 .90 .93];
paint([1 1 1]); g.fillRect(0,0,W,H);
if page==1
    heading='Availability sensitivity';
    titles={'A    Repair time','B    Operating lifetime','C    All devices initially up','D    Steady state and first 24 h'};
    xlab={'MTTR (h)','MTBF (h)','Elapsed time (h)','Technicians'};
    ylab={'Steady availability (%)','Steady availability (%)','Expected availability (%)','Availability (%)'};
    xt={0:1:4,4:2:16,0:4:24,1:3}; yt={40:10:100,40:10:100,70:5:100,70:4:86};
    notes={sprintf('2-tech limit %.3f h',Rstar),sprintf('2-tech limit %.3f h',Bstar),...
        sprintf('Target %.0f%%',100*target),'Blue = steady, green = 24 h'};
else
    heading='Staffing decision boundaries';
    titles={'E    Target and repair limit','F    Fleet size','G    Feasible below each line','H    Minimum staffing'};
    xlab={'Required availability (%)','ECG devices','MTBF (h)','MTTR (h)'};
    ylab={'Maximum MTTR (h)','Maximum MTTR (h)','MTTR (h)','ECG devices'};
    xt={65:5:100,[1 4:4:20],4:2:16,[.1 .5 1 1.5 2 2.5]}; yt={0:1:5,0:.5:2,0:1:4,[1 5 10 15 20]};
    notes={'Reference at 80% and 2 h','Target 80%','Black dot = original','Grey = infeasible'};
end
label(['ECG maintenance   /   ' heading],62,73,43,1,0,ink);
label('Technicians',1320,69,28,1,0,muted);
for k=1:size(colors,1)
    u=1530+155*(k-1); paint(colors(k,:)); g.fillRect(u,49,62,8);
    label(num2str(k),u+78,65,29,1,0,ink);
end
for i=1:4
    j=i+4*(page-1); x=xx{i}; y=yy{i}; tx=xt{i}; ty=yt{i};
    L=150+1170*mod(i-1,2); top=250+700*floor((i-1)/2); w=985; h=438;
    xl=tx([1 end]); yl=ty([1 end]);
    if j==4, xl=[.5 3.5]; end
    if j==6, yl(2)=2.1; end
    if j==8, xl=x([1 end]); yl=[.5 size(y,1)+.5]; w=866; end
    X=@(a) round(L+w*(a-xl(1))/diff(xl));
    Y=@(a) round(top+h-h*(a-yl(1))/diff(yl));
    label(titles{i},L-72,top-81,34,1,0,ink);
    label(ylab{i},L,top-25,26,0,0,muted);
    label(notes{i},L+w,top-25,25,0,1,muted);
    label(xlab{i},L+w/2,top+h+94,27,1,.5,ink);
    g.setStroke(java.awt.BasicStroke(2));
    for a=tx
        paint(gridColor); g.drawLine(X(a),top,X(a),top+h);
        label(num2str(a),X(a),top+h+41,26,0,.5,muted);
    end
    for a=ty
        paint(gridColor); g.drawLine(L,Y(a),L+w,Y(a));
        label(num2str(a),L-18,Y(a)+9,26,0,1,muted);
    end
    paint(muted); g.drawRect(L,top,w,h);
    if j==8
        %% Draw contiguous runs of identical staffing values, including infeasible cells.
        cmap=[.82 .82 .82; parula(size(y,1))]; edges=X([x(1) (x(1:end-1)+x(2:end))/2 x(end)]);
        for n=1:size(y,1)
            cuts=[1 find(diff(y(n,:))~=0)+1 numel(x)+1];
            for t=1:numel(cuts)-1
                c=cuts(t); paint(cmap(1+y(n,c),:));
                g.fillRect(edges(c),Y(n+.5),edges(cuts(t+1))-edges(c),Y(n-.5)-Y(n+.5));
            end
            paint(cmap(n+1,:)); g.fillRect(L+w+22,Y(n+.5),32,Y(n-.5)-Y(n+.5));
            if ismember(n,ty), label(num2str(n),L+w+66,Y(n)+9,24,0,0,muted); end
        end
        dot(X(R),Y(size(yy{3},1)),ink,23); dot(X(R),Y(size(yy{3},1)),[1 1 1],13);
        continue
    end
    paint(muted);
    if j<=6
        ref=R; if j<=4, ref=100*target; end
        for d=0:24:w-14, g.drawLine(L+d,Y(ref),L+d+14,Y(ref)); end
    end
    if ismember(j,[1 2 5])
        refs=[R B 0 0 100*target]; u=X(refs(j));
        for d=0:18:h-8, g.drawLine(u,top+d,u,top+d+8); end
    end
    g.setStroke(java.awt.BasicStroke(5));
    if j==4
        offsets=[43 -20];
        for k=x
            u=X(k); v=Y(y(:,k)); paint(gridColor); g.drawLine(u,v(1),u,v(2));
            for s=1:2
                dot(u,v(s),colors(s,:),22);
                label(sprintf('%.2f%%',y(s,k)),u,v(s)+offsets(s),24,1,.5,colors(s,:));
            end
        end
    else
        for k=size(y,1):-1:1
            paint(colors(k,:)); g.drawPolyline(int32(X(x)),int32(Y(y(k,:))),int32(numel(x)));
        end
        if j==1, dot(X(Rstar),Y(100*target),colors(2,:),20); end
        if j==2, dot(X(Bstar),Y(100*target),colors(2,:),20); end
        if j==7, dot(X(B),Y(Rstar),colors(2,:),23); dot(X(B),Y(R),[0 0 0],14); end
    end
end
assert(javax.imageio.ImageIO.write(im,'png',java.io.File(path)),'PNG writer unavailable.');
    function paint(rgb)
        rgb=int32(round(255*rgb)); g.setColor(java.awt.Color(rgb(1),rgb(2),rgb(3)));
    end
    function label(str,px,py,sz,bold,align,col)
        paint(col); g.setFont(java.awt.Font('SansSerif',bold,sz));
        fm=g.getFontMetrics(); g.drawString(str,int32(round(px-align*double(fm.stringWidth(str)))),int32(py));
    end
    function dot(px,py,col,diam)
        paint(col); g.fillOval(round(px-diam/2),round(py-diam/2),diam,diam);
    end
end

function imagePDF(path,files)
%% A single RGB JPEG stream on each PDF page, with byte-accurate cross references.
fid=fopen(path,'wb'); assert(fid>=0,'Cannot create the sensitivity PDF.');
release=onCleanup(@() fclose(fid)); offsets=zeros(1,8);
fprintf(fid,'%%PDF-1.4\n');
object(1); fprintf(fid,'<< /Type /Catalog /Pages 2 0 R >>\nendobj\n');
object(2); fprintf(fid,'<< /Type /Pages /Kids [3 0 R 6 0 R] /Count 2 >>\nendobj\n');
for i=1:2
    im=javax.imageio.ImageIO.read(java.io.File(files{i}));
    w=double(im.getWidth()); h=double(im.getHeight()); ph=900*h/w;
    rgb=im; model=im.getColorModel();
    if model.hasAlpha()
        rgb=java.awt.image.BufferedImage(w,h,1); g=rgb.createGraphics();
        g.setColor(java.awt.Color.WHITE); g.fillRect(0,0,w,h); g.drawImage(im,0,0,[]); g.dispose();
    end
    buf=java.io.ByteArrayOutputStream();
    assert(javax.imageio.ImageIO.write(rgb,'jpg',buf),'JPEG writer unavailable.');
    data=typecast(buf.toByteArray(),'uint8');
    n=3*i; object(n);
    fprintf(fid,['<< /Type /Page /Parent 2 0 R /MediaBox [0 0 900 %.4f] ' ...
        '/Resources << /XObject << /Im %d 0 R >> >> /Contents %d 0 R >>\nendobj\n'],ph,n+2,n+1);
    content=sprintf('q 900 0 0 %.4f 0 0 cm /Im Do Q\n',ph);
    object(n+1); fprintf(fid,'<< /Length %d >>\nstream\n%sendstream\nendobj\n',numel(content),content);
    object(n+2); fprintf(fid,['<< /Type /XObject /Subtype /Image /Width %d /Height %d ' ...
        '/ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length %d >>\nstream\n'],w,h,numel(data));
    fwrite(fid,data,'uint8'); fprintf(fid,'\nendstream\nendobj\n');
end
xref=ftell(fid); fprintf(fid,'xref\n0 9\n0000000000 65535 f \n');
fprintf(fid,'%010d 00000 n \n',offsets);
fprintf(fid,'trailer\n<< /Size 9 /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n',xref);
    function object(id)
        offsets(id)=ftell(fid); fprintf(fid,'%d 0 obj\n',id);
    end
end
%%@EDL:ECG_Week11.m
function [out,fig]=ECG_Week11(makePlot)
fig=[];
%% Equilibrium Monte Carlo for the cost criterion. Reuse each uniform across policies.
if nargin==0,makePlot=true;end
m=edl.model(15);c=m.constants;n=20000;D=c.D; K=1:D;
saved=rng;guard=onCleanup(@()rng(saved));
rng(70311,'twister');u=rand(n,1);
out=struct('model',m,'seed',70311,'N',n,'checkpoints',[500 2000 n]);
out.costs=zeros(n,D);out.exact=zeros(1,D);out.stationary=zeros(D,D+1);
out.expectedDown=zeros(1,D);out.checkpointCI=zeros(3,3,D);
for k=K
    w=[1 cumprod((D:-1:1)/c.life*c.repair./min(k,1:D))];
    prob=w/sum(w);out.stationary(k,:)=prob;
    out.expectedDown(k)=prob*(0:D)';
    out.exact(k)=k*c.wage+c.penalty*out.expectedDown(k);
    [~,s]=edl.exact(m,struct('k',k));
    assert(abs(s.cost-out.exact(k))<1e-9);
    cut=cumsum(prob);d=sum(u>cut(1:end-1),2);
    out.costs(:,k)=c.wage*k+c.penalty*d;
    for j=1:3
        out.checkpointCI(j,:,k)=edl.interval(out.costs(1:out.checkpoints(j),k),m.confidence);
    end
end
[~,out.kExact]=min(out.exact);
[~,out.kSample]=min(mean(out.costs));
out.paired21=edl.interval(out.costs(:,2)-out.costs(:,1),m.confidence);
out.exact21=out.exact(2)-out.exact(1);
out.breakEvenPenalty=c.wage/(out.expectedDown(1)-out.expectedDown(2));
fprintf('Equilibrium cost SAR/h for k=1..3: %.6f  %.6f  %.6f\n',out.exact);
fprintf('Exact choice %d. Sample choice %d. Exact C2-C1 %.6f.\n',out.kExact,out.kSample,out.exact21);
fprintf('Paired Monte Carlo C2-C1 = %.5f [%.5f, %.5f].\n',out.paired21);
fprintf('One vs two: equal expected cost at penalty %.6f SAR/device-hour.\n',out.breakEvenPenalty);
if makePlot
    fig=figure('Name','EE703   |   Equilibrium costs','Color','w');
    v=squeeze(out.checkpointCI(end,:,:))';
    errorbar(K(:),v(:,1),v(:,1)-v(:,2),v(:,3)-v(:,1),'o','LineWidth',1.6);hold on;
    plot(K,out.exact,'s','MarkerSize',8,'LineWidth',1.5);
    xlabel('Technicians');ylabel('Cost / SAR per hour');xticks(K);grid on;
    title('Equilibrium cost and pointwise 95% intervals');
    legend('Simulation','Exact','Location','best');
end
end
%%@EDL:ECG_Week12.m
function [results,fig]=ECG_Week12(makePlot)
fig=[];
%% ECG_Week12(true) reproduces the EE703 fleet benchmark with one four-panel figure.
%% ECG_Week12(false) returns the same full results without opening a graphics window.
%% The target is a mean time fraction. Attainment is a separate path-level statistic.
%% All examples use synthetic teaching data. No external toolbox is required.
if nargin<1, makePlot=true; end
m=edl.model(1); m.runs=50000;
D=m.constants.D; L=m.constants.life; R=m.constants.repair;
assert(D==3 && m.duration==24 && m.warmup==0 && L==8 && R==2 ...
    && m.threshold==0.8 && m.confidence==0.95 && m.states.down(1)==0,'Restore the original ECG benchmark.');
counts=[1000 10000 50000];
K=1:3; alpha=1-m.confidence; tau=m.threshold;
results=struct('model',m,'replications',m.runs,'threshold',tau,'checkpoints',counts);
results.checkpointColumns={'n','mean','lower','upper','halfWidth','absoluteError','attainment','sampleSD'};
results.summaryColumns={'technicians','exact24h','steady','sampleMean','lower','upper','attainment','hitLower','hitUpper'};
results.summary=zeros(numel(K),numel(results.summaryColumns));
fprintf('\nEE703   |   ECG fleet   |   %d independent days per staffing level\n',m.runs);
fprintf(' k   Exact 24 h   Steady   Simulated mean [95%% CI]     Days reaching 80%% [95%% CI]\n');
for k=K
    seed=703120+k;
    started=tic;
    r=edl.evaluate(m,struct('k',k),m.runs,seed,true);
    seconds=toc(started);
    a=r.run.samples.availability(:);
    w=r.run.exact.availability; s=r.steady.availability;
    ci=r.intervals.availability; hits=sum(a>=tau);
    est=hits/m.runs;
    %% Exact two-sided Clopper-Pearson interval for the fraction of successful days.
    lo=0; hi=1;
    if hits>0, lo=betaincinv(alpha/2,hits,m.runs-hits+1); end
    if hits<m.runs, hi=betaincinv(1-alpha/2,hits+1,m.runs-hits); end
    %% Cross-check the general solver against a separately derived birth-death model.
    [sCheck,wCheck,statDist]=birthDeath(D,k,L,R,m.duration);
    assert(abs(sCheck-s)<1e-10 && abs(wCheck-w)<1e-10,'Independent availability check failed.');
    C=zeros(numel(counts),numel(results.checkpointColumns));
    for j=1:numel(counts)
        n=counts(j); v=a(1:n); [b,sd,h]=edl.interval(v,m.confidence);
        C(j,:)=[n,b,h,abs(b(1)-w),mean(v>=tau),sd];
    end
    results.staff(k)=struct('k',k,'seed',seed,'seconds',seconds,'window',w,'steady',s,...
        'meanCI',ci,'hits',hits,'hitRate',est,'hitCI',[lo hi],'stationary',statDist,...
        'independentWindow',wCheck,'independentSteady',sCheck,'checkpoints',C,...
        'meanQueue',r.run.exact.queue,'steadyQueue',r.steady.queue,...
        'availability',a,'queue',r.run.samples.queue,'trace',r.run.trace);
    results.summary(k,:)=[k w s ci est lo hi];
    fprintf('%2d    %7.3f%%  %7.3f%%   %7.3f%% [%6.3f, %6.3f]   %6.2f%% [%5.2f, %5.2f]\n',...
        k,100*w,100*s,100*ci(1),100*ci(2),100*ci(3),100*est,100*lo,100*hi);
end
%% Enumeration at fixed thresholds. NaN means none of k=1..3 meets the target.
targets=[0.75 0.80 0.812 0.90 0.99];
decisions=nan(numel(targets),3); decisions(:,1)=targets(:);
for j=1:numel(targets)
    for col=2:3
        idx=find(results.summary(:,col)>=targets(j)-32*eps,1);
        if ~isempty(idx), decisions(j,col)=K(idx); end
    end
end
results.decisionColumns={'target','minimum24h','minimumSteady'};
results.decisions=decisions;
results.kWindow=decisions(2,2); results.kSteady=decisions(2,3);
assert(results.kWindow==2 && results.kSteady==3,'Unexpected benchmark decisions.');
%% In steady state only the MTTR / mean operating life ratio matters at fixed D and k.
%% A separate bisection in that ratio recovers both maintenance boundaries.
bound=zeros(0,6);
for d=[3 4 6 10]
    for k=1:d
        for t=targets
            low=0; high=1;
            while birthDeath(d,k,1,high)>t, high=high*2; end
            for step=1:52
                ratio=(low+high)/2;
                if birthDeath(d,k,1,ratio)>=t, low=ratio; else, high=ratio; end
            end
            bound(end+1,:)=[d k t birthDeath(d,k,L,R) L*low R/low]; %#ok<AGROW>
        end
    end
end
results.boundaryColumns={'devices','technicians','target','baseSteady','maxRepairHours','minLifeHours'};
results.boundaries=bound;
row=bound(:,1)==D & bound(:,2)==2 & bound(:,3)==tau;
results.maxRepair=bound(row,5);results.minLife=bound(row,6);
assert(abs(results.maxRepair-1.961950797802)<1e-9,'Unexpected MTTR threshold.');
fprintf('Minimum staff for a mean of 80%%: %d on day one, %d in steady state.\n',results.kWindow,results.kSteady);
fprintf('Two staff, steady state: repair <= %.9f h at life %.1f h, or life >= %.9f h at repair %.1f h.\n',...
    results.maxRepair,L,results.minLife,R);
fprintf('Intervals are pointwise. Nested checkpoint prefixes are correlated.\n');
repairGrid=linspace(1.6,2.25,131)';
curves=zeros(numel(repairGrid),3);
for k=K
    for j=1:numel(repairGrid)
        curves(j,k)=birthDeath(D,k,L,repairGrid(j));
    end
end
results.repairHours=repairGrid; results.steadyByRepair=curves;
if makePlot, fig=drawSummary(results); end
end

function [ss,w,statDist]=birthDeath(D,k,L,R,T)
%% Dynamic failure rates and capped repair rates imply a stationary product formula.
i=(0:D)'; lam=(D-i)/L; mu=min(i,k)/R;
statDist=[1;cumprod(lam(1:end-1)./mu(2:end))]; statDist=statDist'/sum(statDist);
reward=1-i/D; ss=statDist*reward;
if nargout<2, return; end
%% Solve Q*u = reward - ss with a pinned component. The time integral follows
%% from the derivative of exp(Q*t)*u and the all-working initial condition.
Q=diag(lam(1:end-1),1)+diag(mu(2:end),-1)-diag(lam+mu);
u=[Q(1:D,1:D)\(reward(1:D)-ss);0];
p0=[1 zeros(1,D)];
w=ss+(p0*expm(T*Q)-p0)*u/T;
end

function fig=drawSummary(s)
%% Colors distinguish the finite horizon, steady operation, and reference lines.
dark=[.08 .20 .32]; teal=[.02 .48 .47]; rust=[.76 .32 .10]; gray=[.39 .44 .5];
colors=[dark;teal;rust]; q=s.summary; v=q(:,1); t=100*s.threshold;
fig=figure('Name','EE703 | ECG maintenance','NumberTitle','off','Color','w',...
    'Units','pixels','Position',[60 50 1120 740],'PaperPositionMode','auto');
subplot(2,2,1); hold on
plot([.6 3.4],[t t],'--','Color',gray,'HandleVisibility','off');
p=plot(v,100*q(:,2),'-o','Color',dark,'MarkerFaceColor',dark,'LineWidth',1.8);
b=plot(v,100*q(:,3),'-s','Color',teal,'MarkerFaceColor',teal,'LineWidth',1.8);
h=errorbar(v+.045,100*q(:,4),100*(q(:,4)-q(:,5)),100*(q(:,6)-q(:,4)),...
    'k.');
set(h,'LineWidth',1.25,'HandleVisibility','off');
title('A   Mean fleet availability'); ylabel('Availability (%)');
xlabel('Technicians'); xlim([.6,3.4]); ylim([72 84]); set(gca,'XTick',v');
legend([p b],{'First day','Steady state'},'Location','southeast'); stylePanel(dark);
subplot(2,2,2);
bar(v,100*q(:,7),.5,'FaceColor',teal,'EdgeColor','none');hold on
h=errorbar(v,100*q(:,7),100*(q(:,7)-q(:,8)),100*(q(:,9)-q(:,7)),'k.');
set(h,'LineWidth',1.1);
for j=1:3
    text(v(j),100*q(j,9)+3,sprintf('%.2f%%',100*q(j,7)),...
        'HorizontalAlignment','center','FontWeight','bold','Color',dark);
end
title('B   Days meeting the 80% threshold'); ylabel('Observed share (%)');
xlabel('Technicians'); ylim([0 100]);set(gca,'XTick',v');stylePanel(dark);
subplot(2,2,3); hold on
for k=1:3
    C=s.staff(k).checkpoints;
    plot(C(:,1),100*C(:,5),'-o','Color',colors(k,:),'LineWidth',1.6,'MarkerSize',4);
end
set(gca,'XScale','log','YScale','log');title('C   Precision of the simulated mean');
xlabel('Independent replications');ylabel('95% half-width (percentage points)');
legend({'1 technician','2 technicians','3 technicians'},'Location','southwest');stylePanel(dark);
subplot(2,2,4);hold on
for k=1:3
    plot(s.repairHours,100*s.steadyByRepair(:,k),'Color',colors(k,:),'LineWidth',1.8);
end
plot([min(s.repairHours) max(s.repairHours)],[t t],'--','Color',gray,'HandleVisibility','off');
plot(s.maxRepair,t,'o','MarkerFaceColor','w','MarkerEdgeColor',dark,'LineWidth',1.5,'HandleVisibility','off');
text(s.maxRepair+.016,t+.8,sprintf('%.4f h',s.maxRepair),'Color',dark,'FontWeight','bold');
title('D   Repair-time sensitivity');xlabel('Mean repair time (h)');
ylabel('Steady availability (%)');legend({'1 technician','2 technicians','3 technicians'},'Location','southwest');stylePanel(dark);
end

function stylePanel(ink)
grid on; box off
set(gca,'FontName','Helvetica','FontSize',10,'LineWidth',.8,'XColor',ink,'YColor',ink);
end
%%@EDL:EngineeringDecisionLab.m
function varargout=EngineeringDecisionLab(varargin)
%% Run EngineeringDecisionLab to open the desktop lab, or call it without graphics.
%% o = EngineeringDecisionLab(1,'optimize');
%% m = edl.model(2); m.constants.load = 500; o = EngineeringDecisionLab(m);
%% o = EngineeringDecisionLab('myModel.json','compare');
if nargin==0
    out=edl.app();
else
    out=edl.solve(varargin{:});
end
if nargout>0,varargout{1}=out;
elseif nargin>0,disp(strjoin(edl.report(out),newline));end
end
%%@EDL:Example_Report.html
<!doctype html><html lang="ar" dir="rtl"><meta charset="utf-8"><title>Engineering Decision Lab</title><style>body{margin:36px auto;max-width:900px;color:#152f45;padding:0 25px;font:16px/1.7 Arial,sans-serif}header{background:#102f43;color:white;padding:17px 24px;border-radius:10px;letter-spacing:2px}h2{color:#08685e;border-bottom:2px solid #a1d9cd;padding-bottom:6px;break-after:avoid;font-size:21px}p{margin:6px 0;overflow-wrap:anywhere;white-space:pre-wrap}p[dir=ltr]{font:14px/1.55 monospace;background:#f2f6f7;padding:8px;border-left:3px solid #168475}img{max-width:100%;}@media print{body{margin:0}p{break-inside:avoid}}</style><body><header dir="ltr">EDL &nbsp; / &nbsp; ENGINEERING DECISION LAB</header><h2>توافر أجهزة تخطيط القلب</h2>
<p dir=ltr>optimize    |    0.208 s    |    9.4.0</p>
<p>الحل أمثل ضمن النموذج ومجال البحث والسماحات العددية.</p>
<p dir=ltr>Optimal within the model and numerical tolerances</p>
<p dir=ltr>x = {"k":2}</p>
<p dir=ltr>objective = 2    |    horizon = window</p>
<p dir=ltr>decision metrics = {"availability":0.810796643624864,"queue":0.010309362610930791}</p>
<p dir=ltr>constraint margins = 0.01079664</p>
<p dir=ltr>steady metrics = {"availability":0.796812749003984,"queue":0.011952191235059827}</p>
<p>تحقيق الحد في التكرارات الفردية ضمن نافذة القياس  59.850%</p>
<p>قيد متوسط الأداء يختلف عن اشتراط النجاح في نسبة محددة من التكرارات.</p>
<h2>مخرجات نافذة القياس والتحقق</h2>
<p dir=ltr>n = 2000    seed = 704    CI = 95.000%    work = 27804</p>
<p dir=ltr>availability     mean 0.81281913     [0.809265711, 0.816372549]</p>
<p dir=ltr>exact = 0.8107966436     |error| = 0.002022</p>
<p dir=ltr>queue     mean 0.0108195355     [0.00944122228, 0.0121978487]</p>
<p dir=ltr>exact = 0.01030936261     |error| = 0.0005102</p>
<p>الفواصل تخص كل متوسط على حدة. الاتفاق العددي مع معادلة لا يثبت مطابقة الواقع.</p>
<p dir=ltr>Precision and stopping = {"looks":[],"reason":"fixed","metric":"availability","work":0,"finalHalfWidth":0.003553419333479191,"precisionMet":true,"degenerate":false}</p>
<p dir=ltr>Approximate n for a future run = {"availability":1011,"queue":152}</p>
<p dir=ltr>Input diagnostics = {"uniform":{"law":"uniform","n":2000,"expected":0.5,"mean":0.5047759325772118,"theoretical_sd":0.2886751345948129,"sd":0.28906947435269028,"D":0.01711225581437653,"KS":0.6015090866947148,"lag":-0.012219888087287912,"test":"Approximate two-sided KS p; lag 1 of source uniforms"}}</p>
<h2>طريقة الحل وفحص الأمثلية</h2>
<p dir=ltr>integer / stochastic / enumerate     visited = 3    exhaustive = 1</p>
<p dir=ltr>The finite decision domain fits the evaluation budget.</p>
<p dir=ltr>search seed = 703   sample budget per point = 500    search objective = 2</p>
<p dir=ltr>{"method":"enumerate","objective":2,"feasible":true,"evaluations":3,"seconds":0.029185056686401368}</p>
<p dir=ltr>Theory for signed minimization = {"curvature":"unclassified","convexProblem":[],"hessian":[],"gradient":[],"active":[],"multipliers":[],"stationarity":[],"complementarity":[],"gapBound":[],"note":"No deterministic quadratic proof available."}</p>
<p dir=ltr>{"k":1}   f = 1   feasible = 0   {"availability":0.7615434508420649,"queue":0.2110908238349117}</p>
<p dir=ltr>steady = {"availability":0.7323943661971829,"queue":0.25352112676056379}</p>
<p dir=ltr>{"k":2}   f = 2   feasible = 1   {"availability":0.810796643624864,"queue":0.010309362610930791}</p>
<p dir=ltr>steady = {"availability":0.796812749003984,"queue":0.011952191235059827}</p>
<p dir=ltr>{"k":3}   f = 3   feasible = 1   {"availability":0.8133333292546381,"queue":0}</p>
<p dir=ltr>steady = {"availability":0.7999999999999998,"queue":0}</p>
<h2>الحل الرياضي وترتيب الحالات</h2>
<p dir=ltr>Q = [[-0.375,0.375,0,0],[0.5,-0.75,0.25,0],[0,1,-1.125,0.125],[0,0,1,-1]]</p>
<p dir=ltr>R = [[1,0],[0.6666666666666667,0],[0.33333333333333339,0],[0,1]]</p>
<p dir=ltr>metricNames = ["availability","queue"]</p>
<p dir=ltr>stateNames = ["down"]</p>
<p dir=ltr>states = [0,1,2,3]</p>
<p dir=ltr>pi0 = [1,0,0,0]</p>
<p dir=ltr>piEnd = [0.5099604154645564,0.3824700115202777,0.09561741611579509,0.011952156899373902]</p>
<p dir=ltr>piWindow = [0.5394676092836879,0.3637640749181454,0.08645895318723757,0.010309362610930791]</p>
<p dir=ltr>piSteady = [0.5099601593625497,0.38247011952191237,0.09561752988047814,0.011952191235059827]</p>
<p dir=ltr>estimand = "Mean reward over the measurement window"</p>
<h2>أول انتقالات المسار الأول</h2>
<p dir=ltr>{"time":0.46210366611480577,"start":0,"event":"Failure","before":{"down":0},"after":{"down":1},"clocks":[0.46210366611480577,null],"weight":0.019254319421450239}</p>
<p dir=ltr>{"time":1.7321363610519139,"start":0.46210366611480577,"event":"Repair","before":{"down":1},"after":{"down":0},"clocks":[7.043057703750538,1.2700326949371082],"weight":0.05291802895571284}</p>
<p dir=ltr>{"time":2.4060909818617457,"start":1.7321363610519139,"event":"Failure","before":{"down":0},"after":{"down":1},"clocks":[0.6739546208098318,null],"weight":0.02808144253374299}</p>
<p dir=ltr>{"time":5.06553005217041,"start":2.4060909818617457,"event":"Failure","before":{"down":1},"after":{"down":2},"clocks":[2.6594390703086647,5.420028800728154],"weight":0.11080996126286103}</p>
<p dir=ltr>{"time":6.3058752337792669,"start":5.06553005217041,"event":"Repair","before":{"down":2},"after":{"down":1},"clocks":[14.914977745820334,1.2403451816088567],"weight":0.05168104923370235}</p>
<p dir=ltr>{"time":6.689294531048146,"start":6.3058752337792669,"event":"Repair","before":{"down":1},"after":{"down":0},"clocks":[18.976829215866304,0.38341929726888016],"weight":0.015975804052869987}</p>
<p dir=ltr>{"time":6.79203179654659,"start":6.689294531048146,"event":"Failure","before":{"down":0},"after":{"down":1},"clocks":[0.1027372654984441,null],"weight":0.004280719395768499}</p>
<p dir=ltr>{"time":7.556087341151907,"start":6.79203179654659,"event":"Repair","before":{"down":1},"after":{"down":0},"clocks":[0.871368502391137,0.7640555446053174],"weight":0.031835647691888218}</p>
<p dir=ltr>{"time":10.08908605774692,"start":7.556087341151907,"event":"Failure","before":{"down":0},"after":{"down":1},"clocks":[2.532998716595013,null],"weight":0.10554161319145887}</p>
<p dir=ltr>{"time":12.278846424300403,"start":10.08908605774692,"event":"Failure","before":{"down":1},"after":{"down":2},"clocks":[2.189760366553482,4.007754677120631],"weight":0.09124001527306176}</p>
<p>القيمة null في ساعة الحدث تعني أن الساعة غير نشطة.</p>
<h2>حدود النظام وافتراضاته</h2>
<p>كل الأجهزة تبدأ سليمة. الزمن بالساعة. نبحث عن أقل عدد من الفنيين يحقق التوافر المطلوب.</p>
<p>هندسة الأجهزة الطبية والصيانة</p>
<p>الزمن بالساعة. معدلات الأحداث لكل ساعة. التوافر نسبة بين صفر وواحد. الطابور عدد الأجهزة المنتظرة.</p>
<p>أجهزة متطابقة بأعمار تشغيل أسية مستقلة. أزمنة الإصلاح أسية مستقلة. لكل فني جهاز واحد في اللحظة نفسها. الأجهزة المعطلة تنتظر إذا انشغل الفنيون. المدخلات تعليمية.</p>
<p>عند تعطل i من الأجهزة يبلغ معدل العطل (D-i)/life ومعدل إتمام الإصلاح min(i,k)/repair. التوافر متوسط زمني للكسر 1-i/D.</p>
<h2>متغيرات القرار ومدخلات النموذج</h2>
<p dir=ltr>1 &lt;= k &lt;= 3    (int)</p>
<p dir=ltr>constants = {"D":3,"life":8,"repair":2}</p>
<p dir=ltr>baseline = {"k":1}</p>
<h2>نموذج الأحداث وساعات الانتقال</h2>
<p dir=ltr>GSMP   (S, E, E(s), F, T, reset, x0)</p>
<p dir=ltr>State bounds [initial, maximum] = {"down":[0,3]}</p>
<p dir=ltr>Measurement [0, 24)   T = 24</p>
<p>الحالة تبدأ عند القيمة الأولى وحدها الأدنى صفر. التحديثات تقرأ الحالة السابقة معًا.</p>
<p dir=ltr>E1  Failure   enabled if (1) &gt; 0</p>
<p dir=ltr>F = Exp(rate = (D-down)/life), rate = 0 disables    T(s) = {"down":"down+1"}</p>
<p dir=ltr>E2  Repair   enabled if (1) &gt; 0</p>
<p dir=ltr>F = Exp(rate = min(k,down)/repair), rate = 0 disables    T(s) = {"down":"down-1"}</p>
<p>يفوز أقصر زمن متبقٍ، والتعادل يحسمه ترتيب القائمة قبل إعادة تقييم شروط التفعيل.</p>
<p>تتجدد الساعة الأسية بعد الانتقال. تبقى الساعات الأخرى ما دامت مفعلة، وتُسحب من جديد بعد وقوع الحدث أو إعادة التفعيل.</p>
<p dir=ltr>Y = integral r(X(t)) dt / T   over the measurement interval</p>
<p dir=ltr>CTMC: Q(i,j) = sum of rates i -&gt; j,  Q(i,i) = -sum of outgoing rates</p>
<p dir=ltr>p(t) = p(0) exp(Q t)    |    pi Q = 0, sum(pi) = 1</p>
<p dir=ltr>availability = 1-down/D</p>
<p dir=ltr>queue = max(0,down-k)</p>
<h2>الهدف والقيود</h2>
<p dir=ltr>min   k    |    horizon = window</p>
<p dir=ltr>(availability)-(0.80000000000000004) &gt;= 0</p>
<h2>مرجع التحقق وملاحظات الباحث</h2>
<p>مع فنيين يبلغ المتوسط التحليلي لأول 24 ساعة 0.81079664 ويبلغ في الاستقرار 0.79681275. ثلاثة فنيين يحققون 0.80 في الاستقرار. عند تغيير D حدّث الحد الأعلى للحالة down ومجال k.</p>
</body></html>
%%@EDL:Models_AR.md
# دليل النماذج والتجارب

ابدأ من مسألة تشبه **طريقة عمل نظامك**. إذا تغيّرت الحالة عند وقوع حدث، فاختر نموذج أحداث. إذا تحدّثت الحالة عند فواصل منتظمة بمصفوفة احتمالات، فاختر نموذج ماركوف. إذا كانت كل تجربة تعطي ناتجًا مباشرة من مدخلات ثابتة أو عشوائية، فاختر نموذج المعادلات. احفظ نسخة مستقلة قبل تخصيص المثال.

## اختيار نقطة البداية

| الملف داخل مجلد `models` | متى أستخدمه؟ | فحص مرجعي للمدخلات الأصلية |
|---|---|---|
| [01_ECG.json](models/01_ECG.json) | أعطال وإصلاحات وموارد صيانة مشتركة | فنيان لأول 24 ساعة، وثلاثة للاستقرار عند هدف 80٪ |
| [02_Solar.json](models/02_Solar.json) | معادلة مدخلها عشوائي وقيد على المتوسط | لوحان، متوسط هامش نظري 130 واط مع احتمال عجز 29.6875٪ |
| [03_Router.json](models/03_Router.json) | طابور محدود بسعة صحيحة | 4 أماكن لأول 24 وحدة زمن و5 للاستقرار |
| [04_Markov.json](models/04_Markov.json) | انتقالات عشوائية على خطوات متقطعة | احتمال التشغيل النهائي بعد 24 خطوة نحو 0.800000012 |
| [05_Dispatch.json](models/05_Dispatch.json) | تكلفة تربيعية وقرارات مستمرة | إنتاج 66.667 و33.333 بتكلفة 6666.667 تقريبًا |
| [06_Weibull.json](models/06_Weibull.json) | ساعة عطل غير أسية وإصلاح محدد المدة | متوسط زمن التشغيل النظري 7.222 ساعة تقريبًا |
| [07_iPhone16.json](models/07_iPhone16.json) | اختيار بديل من منحنيات تجريبية | ملف 35 واط يعطي 48 دقيقة |
| [08_iPhone17.json](models/08_iPhone17.json) | بدائل متعادلة | ملفا 40 و70 واط يعطيان 33 دقيقة لكل منهما |
| [09_iPhone18.json](models/09_iPhone18.json) | مقارنة القدرة الاسمية بزمن الشحن | ملف 40 واط يعطي 24 دقيقة |
| [10_Linear.json](models/10_Linear.json) | برمجة خطية بموارد محدودة | الكميتان 6 و4 والتكلفة 38 |
| [11_Mixed.json](models/11_Mixed.json) | قرارات صحيحة ومستمرة في مسألة خطية | 3 خوادم محلية و4 وحدات مستأجرة بتكلفة 100 |
| [12_Inventory.json](models/12_Inventory.json) | تكلفة متوقعة تحت طلب عشوائي | الأمثل النظري 110 وحدات والخسارة المتوقعة 15 |
| [13_GSMP.json](models/13_GSMP.json) | ساعات متنافسة ومكوّنات تتغير بصورة مستقلة | توافر المكوّن الأول يساوي 15/21 في كل مسار |
| [14_Template.json](models/14_Template.json) | إعداد تجربة جديدة من أصغر مثال قابل للتشغيل | القرار 5 والخسارة صفر |
| [15_ECGCost.json](models/15_ECGCost.json) | تكلفة طاقم الإصلاح والتعطل في الاستقرار | فني واحد وتكلفة 179.507 ريال للساعة |

هذه الفحوص خاصة بالقيَم الافتراضية. قارن التقديرات العشوائية بمرجعها مع مراعاة خطأ المعاينة. لا تتوقع أن تطابق عيّنة محدودة المتوسط النظري بالضبط.

## نقل مسألة جديدة إلى المختبر

1. اكتب السؤال بحيث يحدد المخرج، وأفق القياس، والقرار الذي تملكه. ضع حدود النظام في `description`، والافتراضات في `assumptions`، والوحدات في `units`، والقانون في `laws`.
2. ضع المعطيات المعروفة في `constants`، والعشوائية في `random`، وما تختاره في `variables`. مثال تعريف القرار الصحيح هو `"k": [1,3,"int"]`. استخدم `"real"` للقيم المستمرة. احرص على فرادة أسماء المدخلات والحالات والمخرجات.
3. عرّف المخرجات في `metrics` ثم اختر `objective` واتجاهه `sense`. في النموذج العشوائي، ضع خسارة التجربة نفسها ضمن المخرجات ليحسب المحرك متوسطها. مربع متوسط الخطأ يختلف عادة عن متوسط مربع الخطأ.
4. أضف القيود مثل `x+y>=demand`. إذا كتبت `x+y-demand` فشرط القبول هو أن تكون قيمته غير سالبة. عند وضع حد ثانٍ، استخدم `objective2` و`threshold` مع `sense2="max"` لحد أدنى أو `sense2="min"` لحد أعلى.
5. اضبط `baseline` لقرار مرجعي ثابت وابدأ به قائمة `scenarios`. أعد تسمية مفاتيح القرارات في كليهما عند تغيير أسماء المتغيرات. راجع المخرجات لكل بديل قبل إطلاق البحث.
6. ضع في `validation` اختبارًا يمكن إجراؤه مستقلًا. احذف أي مرجع من المثال لم يعد يطابق مسألتك. افحص حساسية القرار لتغيير افتراض جوهري، واحتفظ ببيانات تحقق مستقلة إذا أردت تطبيقه ميدانيًا.

## تجارب تكشف أخطاء تفسير النتائج

### 1. التوافر في يوم التشغيل الأول

في نموذج الصيانة، ابدأ بفنيين وثلاثة أجهزة سليمة. عند تعطل جهاز واحد من ثلاثة، يصبح معدل العطل التالي 2/8 ومعدل إتمام الإصلاح 1/2 لكل ساعة. احتمال أن يكون الحدث التالي إصلاحًا هو 2/3. قارن ذلك بصف الحالة 1 من مصفوفة المعدلات. عند تغيير عدد الأجهزة، حدّث الحد الأعلى للحالة `down` ومجال الفنيين والسيناريوهات.

يتحقق هدف متوسط التوافر لدى فنيين في اليوم الأول لأن البداية خالية من الأعطال. في الاستقرار يصبح المتوسط نحو 79.6813٪. عند تثبيت عدد الأجهزة ومتوسط عمر التشغيل يمكن اختبار حد زمن الإصلاح البالغ 1.96195 ساعة تقريبًا. افصل أثر تغيّر زمن الإصلاح عن أثر تغيير مدة القياس.

شغّل `s = ECG_Week12(false)` لتجربة 50 ألف تكرار لكل بديل في الأسبوع الثاني عشر، أو استبدل `false` بـ`true` لفتح الرسم. تعيد التجربة استخدام أول 1000 ثم 10000 ثم 50000 تكرار من المسار الحسابي لكل بديل. فترات الثقة عند هذه النقاط منفردة، وتتشارك عينات متداخلة. تعرض `s.summary` نتائج البدائل، وتوضح `s.summaryColumns` أسماء الأعمدة. يعرض `s.staff(2).checkpoints` تطور تقديرات الفنيين و`s.boundaries` حدود القرار عند تغيير العدد والهدف. احتفظ بالفرق بين تلبية متوسط التوافر وبين نسبة الأيام التي حقق فيها النظام 80٪ على الأقل. يبدأ كل يوم محاكى بأجهزة سليمة مستقلة عن تكرارات الأيام الأخرى.

### 2. موثوقية المورد ومتوسط الإنتاج

في نموذج الطاقة، التوليد عند لوحين يساوي 0.8 مضروبًا في الإشعاع. يظهر العجز إذا انخفض الإشعاع عن 437.5. تحت التوزيع المنتظم المفترض يكون احتمال العجز `(437.5−200)/800`. أضف القيد `risk<=0.05` إلى قيد الهامش وقارن القرارين. نظريًا يتطلب الحد الجديد أربعة ألواح. راجع دقة تقدير الخطر، خصوصًا إذا لم ترصد أي حالة عجز في عينة صغيرة.

### 3. القرار الأمثل تحت ضوضاء المحاكاة

في نموذج المخزون، معامل العجز 3 ومعامل الفائض 1. النسبة الحرجة `3/(3+1)=0.75` تضع الحل عند المئين 75 للطلب. مع التوزيع المنتظم يكون القرار 110. تبلغ الخسارة المتوقعة عند 109 وعند 111 مقدار 15.05، بفارق 0.05 فقط عن الحل. غيّر عدد التكرارات والبذرة وسجّل القرار والكلفة في كل تشغيل. قد تكون الخسارة المقدرة مستقرة بينما يتغير ترتيب البدائل.

### 4. ذاكرة ساعات الأحداث

في النموذج 13، يعمل المكوّن الأول خمس ساعات ويتوقف ساعتين. إذا تعطّل الثاني عند الساعة 3، يتبقى ساعتان لتعطل الأول. تتبع الساعة الأولى بعد الحدث وتحقق من أنها لا تبدأ خمس ساعات جديدة. على النافذة من صفر حتى 21 ساعة، تتكرر ثلاث دورات للمكوّن الأول. يجب أن تتحقق أيضًا هوية `series + parallel = upA + upB` لكل مسار. الحدث عند نهاية القياس لا يضيف مساحة زمنية إلى المتوسط.

## مصدر الأمثلة وحدود الاستدلال

تطابق النماذج من 01 إلى 06 معادلات [الأمثلة الأصلية](https://github.com/DrHMAlanazi/ee703-output/blob/main/cases.json). أضيفت شروح وسيناريوهات وقيمة شكل محايدة يتجاهلها المؤقت الثابت في المثال 06. نماذج 10 إلى 14 تمارين إضافية بمدخلات افتراضية.

تستخدم النماذج من 07 إلى 09 أرقام [ملف الشحن في المشروع](https://github.com/DrHMAlanazi/ee703-output/blob/main/charging.js). جرى نقل الروابط والأوقات كما وردت فيه، دون تدقيق خارجي مستقل. يعرض `profileData` صفًا لكل بديل حسب `profileColumns`. تحفظ `sourceLinks` الروابط المنقولة. المعادلات في `metrics` تضم الأرقام نفسها صراحة، لذلك يلزم تحديثها عند تغيير الجدول. استخدم `soc_start` و`soc_target` ككسرين بين 0.20 و0.80، مع فارق لا يقل عن 0.001.

زمن الشحن هو فرق وقتين من دورة متصلة باستيفاء خطي على جانبي 50٪. وقت 20٪ للطراز 17 تقديري. بيانات الطراز 16 تأتي من اختبارين مختلفين. فرق دقيقة أو دقيقتين بين القياسات يحتاج تجارب مكررة قبل ترجيح شاحن على آخر. عند التعادل يمكن إدراج التكلفة أو خاصية أخرى كمعيار موثّق إضافي.
%%@EDL:README.md
# مختبر القرار الهندسي

**Engineering Decision Lab · MATLAB**

**مشروع مقرر EE703**  
جامعة الملك عبدالعزيز، كلية الهندسة، قسم الهندسة الكهربائية وهندسة الحاسبات  
الفصل الدراسي الأول من العام الدراسي 2026–2027

**إعداد الطالب** حامد محمد العنزي · **الرقم الجامعي** `2500012`  
**أستاذ المقرر** البروفيسور عبدالله أبو صرة · [Google Scholar](https://scholar.google.com/citations?user=jSlvI8YAAAAJ&hl=en)

## تشغيل الإصدار 1.3

للتشغيل من ملف واحد، ارفع `EDL_Start_v11.m` إلى مجلد مستقل في MATLAB Drive أو افتحه في MATLAB على جهازك. اضغط **Run** لفتح المختبر. يشمل الملف جميع الشفرات والنماذج والدليل. يفكها في مجلد `EDL` بجواره، ولا يستبدل أي مجلد موجود. إذا حمّلت الحزمة المضغوطة فيكفي فكها وفتح مجلد الإصدار. استخدم إحدى الطريقتين.

لتشغيل اختبارات الحسابات والواجهة والرسوم قبل فتح المختبر، استخدم الأمر التالي من مجلد ملف التشغيل الواحد.

```matlab
%% Install, run the native regression suite, then open the lab
EDL_Start_v11('test')
```

يعرض سجل الأوامر نتيجة كل مرحلة. يوقف أول خطأ مسار الاختبار ويظهر موضعه. تستخدم الاختبارات ملفات مؤقتة وتتحقق من حفظ الصور وملفات دراسة الحساسية. اختبارات الواجهة تستدعي وظائف عناصر التحكم مباشرة. يلزم فحص مرئي منفصل لتنسيق النص العربي وحوارات النظام ونوافذ تأكيد الإغلاق.

## البداية وإنشاء دراسة من الصفر

تفتح شاشة البداية دون اختيار مسألة. اضغط بطاقة من النماذج الخمسة عشر للاطلاع على مدخلاتها، أو اختر **إنشاء جديد**. استخدم **الرئيسية** للعودة إلى البطاقات و**متابعة** لاستئناف عملك في الجلسة. افتح **دليل المراحل** للاطلاع على مسار المقرر.

### برمجة خطية بمتغيّرين

1. اختر **إنشاء مسألة خطية** واكتب عنوانها ووحدات الدراسة. سمِّ المتغيرين وحدد حدودهما. اترك الحد الأعلى فارغًا إذا كان يتحدد بقيود الموارد وحدها.
2. اختر التعظيم أو التصغير وأدخل معامل كل متغير في دالة الهدف. يقبل هذا المسار قيمًا كسرية.
3. أدخل صفًا لكل مورد أو قيد. ضع المعاملين بالترتيب نفسه، ثم العلاقة والطرف الأيمن. لتغيير مورد واحد اكتب الحد البديل في صفه فقط.
4. أدخل قيم الخطة التي تريد اختبارها، أو اتركهما فارغتين. احسب الحل وراجع نقاط تقاطع الحدود التي تجتاز كل القيود، وقيمة الهدف عند كل نقطة. افحص استهلاك الموارد قبل اعتماد خطة ذات قيمة أعلى.
5. افتح الدراسة في المختبر لحفظ النموذج أو تصدير التقرير. يعرض تبويب التحليل حدود المنطقة الممكنة والحل الأمثل والخطة المقترحة. اختر Feasible region للأصل وRevised region للبديل. يعيد **تعديل المسألة** فتح المدخلات الموجّهة. إذا عدّلت صياغة النموذج يدويًا في المحرر العام، يتوقف عرض التحليل الهندسي السابق منعًا لإظهار نتائج قديمة.

### دراسة هندسية عامة

اختر **إنشاء دراسة عامة** لبناء المعادلات أو دراسة المحاكاة. حدّد القرار والثوابت والمقاييس، ثم راجع الصياغة وانقلها إلى المختبر. استخدم تبويب التحقق لمقارنة حالة بسيطة بحساب يدوي، وتبويب التجارب لتغيير افتراض واحد في كل مرة. تتوفر الأمثلية عند حاجتك إلى البحث عن بديل أفضل.

## تفسير النتائج في الإصدار 1.3

بعد إكمال الدراسة افتح **النتائج** ثم **تفسير النتائج**. جرّب الأمثلية في النموذج 01. يوضح الشرح سبب اجتياز فنيَّين حد التوافر في اليوم الأول، ومدى قرب النتيجة من الحد عند تغيير الأفق إلى الاستقرار. تُغلق نافذة التفسير عند تغيير المدخلات أو تشغيل دراسة أخرى.

- **الشرح المحلي** يظهر فورًا، من حسابات MATLAB، دون مفتاح أو إنترنت. يشرح القرار والقيود وفواصل الثقة، أو فروق السيناريوهات وحساسية القرار وضوضاء البحث بحسب الدراسة.
- **OpenRouter** خيار إضافي. راجع الملخص المعروض ثم اضغط **إرسال وطلب التفسير**. عند أول استخدام أدخل [مفتاحك الشخصي](https://openrouter.ai/settings/keys) في نافذة خزنة MATLAB. يتيح زر **إدخال المفتاح أو تغييره** استبداله. يُحفظ المفتاح باسم `EDL_OPENROUTER_API_KEY` في خزنة حسابك على MATLAB Online أو في خزنة جهازك بدءًا من R2024a. للإصدارات الأقدم يمكن إعداد متغير البيئة `OPENROUTER_API_KEY` خارج المشروع. لا تضع المفتاح في ملفات المشروع أو سجل الأوامر.
- **MATLAB Copilot** يجهّز النص لتنسخه إلى **Copilot Chat** في حساب يدعم الخدمة. إذا تعذّر النسخ التلقائي، حدّد النص وانسخه يدويًا.

يطلب التطبيق التفسير من نماذج مجانية فقط بسقف سعر صفري. إذا كان الرد فارغًا أو ناقصًا أو تعذّر الاتصال، يرسل التطبيق الملخص نفسه تلقائيًا إلى نموذج مجاني مختلف. الحد الأقصى ثلاث محاولات إجمالًا، وقد تُحتسب كل محاولة من حصتك المجانية. تعرض النافذة اسم النموذج ورقم المحاولة. يتوقف التبديل عند رفض المفتاح أو نفاد الحصة أو الإبلاغ عن تكلفة. قد تتغير النماذج وحصص الاستخدام، ويظل الشرح المحلي متاحًا عند تعذّر الخدمة. يُرسل النص المعروض إلى OpenRouter ومزوّد النموذج عند الطلب فقط. تجنّب مشاركة أرقام سرية. لا يُضاف رد المساعد إلى تقرير الحسابات. راجع الأرقام في التقرير قبل اعتماد الاستنتاج.

عند مشاركة المجلد يحصل المستلم على الشرح المحلي تلقائيًا. لكل مستخدم مفتاحه الخاص إذا أراد التفسير الخارجي.

## ابدأ من هنا

افتح المجلد الذي يحتوي على `EngineeringDecisionLab.m` في MATLAB وشغّل اسم الدالة. اترك مجلدَي `+edl` و`models` في مكانيهما. يستهدف الكود إصدار R2022b أو أحدث. نستخدم أدوات الأمثلية الاختيارية إذا وجدها، وله طرق بديلة في MATLAB الأساسي.

```matlab
%% Launch the desktop application
EngineeringDecisionLab
```

لأول تجربة اختر نموذج أجهزة تخطيط القلب ثم اضغط **الأمثلية**. في النتائج اقرأ القرار والهامش والفرق بين متوسط العينة والقيمة التحليلية. افتح **التحليل** لتغيير المقياس والرسم. في تبويب الأمثلية بدّل أفق القرار من `window` إلى `steady` وأعد التشغيل. يتغير القرار من فنيين إلى ثلاثة لأن حالة البداية السليمة ترفع التوافر في اليوم الأول. عند المستهدف نفسه يتحقق الاستقرار مع فنيين إذا انخفض متوسط الإصلاح إلى 1.961950798 ساعة أو أقل ضمن الافتراضات المحددة.

**لا تخلط بين أسئلة القرار الثلاثة.** نموذج 15 يقلّل التكلفة المتوقعة في الاستقرار من دون قيد خدمة. نموذج 01 يقلّل طاقم الصيانة المشروط بمتوسط التوافر. اشتراط النجاح في نسبة محددة من الأيام يحتاج قيدًا احتماليًا. هذه أسئلة مختلفة حتى مع تطابق معدلات الأعطال والإصلاحات.

## الواجهة ومسار العمل

1. **النموذج**. اختر مثالًا مشابهًا أو افتح القالب المصغّر. زر جدول القيم والحدود يتيح تعديل الثوابت وقيم البداية ومجال القرار. الحقول المركبة قابلة للتحرير بصيغة JSON. عرّف الوحدات بوضوح لأن المحرك لا يحوّلها تلقائيًا.
2. **المحاكاة**. اترك المصفوفة والأحداث فارغتين للمعادلات المباشرة. استخدم مصفوفة للخطوات المنتظمة، أو أحداثًا لحظة تغيّر حالة النظام. تُعرّف الحالة بالزوج [قيمة البداية، الحد الأعلى] وحدها الأدنى صفر.
3. **التحقق**. أظهر الصياغة الرياضية أولًا. اكتب توقعك اليدوي، ثم افحص الساعات والتحديثات في مسار القيم الأساسية. ضع مرجعًا رقميًا لكل مقياس متاح ووثّق مصدره وأفقه. الملاحظات تنتقل للتقرير. مقارنة مرجع تحليلي تفحص التنفيذ فقط. التحقق الميداني يحتاج قياسات مستقلة.
4. **التجارب**. قارن سيناريوهات ثابتة بأول صف. يمكن تعديل القرارات والثوابت عبر `values` وأزمنة القياس والإحماء وعدد الخطوات في حقول السيناريو. لا تُستبعد القيم المخالفة لقيد التحسين من التجارب. جرّب تصميم الإحماء الآلي في نموذج الأحداث. تبدأ الخطة الأولى بالنافذة الأصلية، وتضيف الثانية نافذة إحماء، وتضاعف الثالثة طول القياس. لا تستبعد البداية إن كان السؤال عن اليوم الأول.
5. **التحليل**. اختر المخرج. الرسوم تشمل التقارب والتوزيع والمسار وتاريخ البحث والبدائل وفروق التجارب وفق نوع الدراسة. اختر «دراسة ضوضاء البحث» في نموذج المخزون لتكرار البحث ببذور وأحجام عينات مختلفة. قارن القرار والقيود وكلفة الحساب. إذا ظهر `analytic=true` استُخدمت قيمة تحليلية في القرار.
6. **الأمثلية**. حدّد اتجاه الهدف، القيود والميزانية. النتيجة التشخيصية غير المستوفية لا تصلح توصية. ارفع الميزانية وغيّر البذور للمسائل التقريبية. لا يؤكد فشل البحث المحدود استحالة الحل.
7. **النتائج**. احتفظ بنسخة النموذج بزر الحفظ. زر التصدير ينشئ مجلدًا منفصلًا يتضمن التقرير القابل للطباعة، النموذج، النتائج التفصيلية، بيانات CSV والرسم الحالي عند التشغيل من الواجهة. ملف MAT يحفظ العينات والبيانات الرقمية بما فيها اللانهاية. JSON يمثّلها بقيمة null. إعادة الاستيراد تحمل تعريف النموذج وتعيد الحساب، فلا تستبدلها بأرشفة النتيجة الأصلية.

## تشغيل الدراسات دون الواجهة

```matlab
%% Fixed evaluation, transient and stationary optimization
m = edl.model(1);
baseline = edl.solve(m,'evaluate');
day = edl.solve(m);
m.horizon = 'steady';
longRun = edl.solve(m);
disp(day.result.x)
disp(longRun.result.x)

%% Sensitivity and threshold sweep, with full reoptimization
repair = edl.sweep(m,'repair',[1.8 1.9 1.96195 2 2.1]);
limits = edl.sweep(m,'threshold',[.75 .80 .812 .99]);

%% Compare using common random numbers and paired differences
s = edl.model(2);
s.paired = true;
plans = edl.solve(s,'compare');

%% Search noise: replications, seeds, evaluation budgets
study = edl.noise(edl.model(12),[100 500 2000],[703 806 914],[60 240]);
path = edl.exportRun(study,pwd);

%% Original coursework and standalone sensitivity analysis
week11 = ECG_Week11(false);
week12 = ECG_Week12(false);
outDir = ECG_Sensitivity();

%% Custom MATLAB function with ode45
rc = CustomODE();
```

لاستكشاف المفاضلة بين هدفين، غيّر حد المؤشر الثاني باستخدام `edl.sweep` وقارن الحلول المستوفية. هذه عينة من المفاضلات ولا تثبت اكتمال جبهة باريتو. يغيّر المسح ثابتًا واحدًا أو حدًا واحدًا في كل مرة. إذا تغيّر حجم الأسطول حدّث كذلك سقف الحالة ومجال الفنيين أو استخدم دالة حساسية الأجهزة المرفقة.

## مثال جديد من الصفر

نموذج طاقة بسيط يصغّر عدد وحدات التخزين باشتراط تغطية 95٪ من حالات الطلب. مقدار التغطية الاسمي 95٪ يختلف عن مستوى الثقة المستخدم لتقدير الاحتمال. يجب أن تكفي العينة للتحقق من الشرط.

```matlab
%% Storage sizing with a probability requirement
p = struct();
p.title = 'Storage sizing';
p.variables.units = {1,12,'int'};
p.constants.capacity = 10;
p.random.demand = {'uniform',50,100};
p.metrics.reserve = 'units*capacity-demand';
p.objective = 'units';
p.sense = 'min';
p.chance = struct('metric','reserve','cutoff',0,'sense','max','required',.95);
p.runs = 4000;
p.seed = 703;
p = edl.model(p);
z = edl.solve(p);
assert(z.feasible && z.result.x.units==10)
disp(z.result.probability)
edl.writeText('Storage.json',edl.encode(p));
```

## لغة النماذج

- الأسماء معرّفات MATLAB إنجليزية فريدة. تجنب أسماء الدوال المحجوزة. اكتب القيم بين علامتي اقتباس عند تعريف تعبير نصي في JSON. المدخلات العشوائية مستقلة وتُسحب مرة لكل تكرار. لبناء ارتباطات استخدم دالة خارجية أو مدخلًا مشتركًا صريحًا.
- العمليات المدعومة هي `+ - * / ^ ** < > <= >= == !=` والدوال `abs sqrt exp log sin cos min max round floor ceil where`. تُطبّق العمليات على العناصر. تقبل min وmax وسيطين. تُقيَّم فروع where كلها، لذلك لا تستخدمها لإخفاء قسمة على صفر. المعادلات تمر بمحلل محدود دون eval.
- التعريفات العشوائية هي `["uniform",a,b]` و`["normal",mean,sd]` و`["exp",mean,0]` و`["weibull",shape,scale]`. وسيط ساعة الحدث الأسي معدل وقوع، بعكس متوسط المدخل العشوائي الأسي. ساعة ويبل تستخدم القيمة كمقياس و`shape` للشكل.
- مقاييس المخرجات تُحسب من المدخلات والقرارات والحالة. لا تجعل مقياسًا يعتمد على مقياس آخر. في الهدف والقيود تمثل أسماء المخرجات متوسطاتها. إذا كان المطلوب متوسط الخسارة التربيعية، عرّف المربع داخل المقياس.
- في حالة ماركوف المتقطع يُستخدم المتغير `state` وفهرسة تبدأ بصفر. المخرج هو مكافأة نهاية الخطوات. في الأحداث المخرج متوسط زمني على نافذة نصف مفتوحة. أي حالة ابتدائية عشوائية أو اعتماد زمني خاص يحتاج تمثيلًا مناسبًا.
- يكتشف المحرك سلاسل ماركوف المستمرة عندما تكون الساعات أسية والحالات أعدادًا صحيحة ولا توجد معلمات عشوائية أخرى. يبني المولد حتى 128 حالة قابلة للوصول. حساب الاستقرار يحتاج توزيعًا وحيدًا وحلًا مستقرًا عدديًا. عند عدم توافره يبقى تقدير النافذة ممكنًا، ويُرفض طلب الاستقرار. الحد الأقصى لمصفوفة ماركوف المتقطعة 256 حالة. توجد حدود عمل وذاكرة للمسارات الكبيرة.
- في نموذج الأحداث العام تحتفظ ساعة الحدث الثابت أو ويبل بزمنها المتبقي ما دامت مفعلة. تُلغى عند التعطيل وتبدأ من جديد بعد التفعيل. عند التعادل يتقدم الحدث السابق في القائمة وتُراجع الشروط، وجميع تعيينات الحدث الواحد تقرأ الحالة السابقة. النماذج التي تتطلب تزامنًا ذريًا تحتاج حدثًا مشتركًا.
- تُقبل القيود `>=` و`<=` و`==` أو هامش عددي مطلوب ألا يقل عن صفر. يُطبَّق هامش السماح العددي العادي على القيود العامة، والحد الثاني يستخدم سماحة الفاصلة العائمة فقط. اختَر وحدات تجعل السماحة ملائمة. حافظ على مجال صالح للمعادلات في كل نقاط البحث.

## الدقة والمنهجية

المحرك يستخدم بذرة مشتركة أثناء البحث ثم يتحقق ببذرة أخرى. في التجارب المستقلة يستخدم فواصل ويلش. عند اختيار الاقتران تُستخدم فروق المسارات ذات المؤشرات المتناظرة. تصحيح بونفيروني يغطي بدائل المخرج الواحد. الفواصل الأخرى نقطية. التقديرات تعتمد استقلال التكرارات، وقد تكون تقريبية للتوزيعات غير الطبيعية. إذا كانت العينة ثابتة لا يُعد عرض الصفر دليلًا على انعدام المخاطر. أعِد التجربة ببذور جديدة عند اتخاذ قرارات متقاربة. إعادة استخدام العينة للتحقق المتكرر تضعف تفسيرها كتحقق مستقل.

خيار `sequential` يوقف تجربة تخطيطية عند دقة محددة أو بلوغ السقف، ثم يولّد عينة مستقلة بالحجم المختار للاستدلال النهائي. لا يضمن ذلك بلوغ الدقة في العينة النهائية. افحص `pilot.precisionMet`. لحدود صالحة معلومة مسبقًا أدخل مجال المخرج فتستخدم خطة التوقف حد هوفدينغ مع توزيع الخطأ على مرات الفحص. دون مجال يُستخدم فاصل t تقريبي مع التصحيح. الفاصل النهائي المعتاد يخص عينة التحقق المستقلة.

```matlab
%% Bounded pilot for shortage probability
m = edl.model(2);
m.stopping = struct('mode','sequential','metric','risk',...
    'batch',500,'maxRuns',20000,'range',[0 1]);
m.precision = .02;
o = edl.solve(m);
disp(o.pilot)
```

القيد الاحتمالي يستخدم الحد الأدنى الأحادي بطريقة كلوبّر وبيرسون لنسبة التكرارات المحققة للشرط. `sense=max` تعني بلوغ الحد أو تخطيه، و`min` تعني عدم تجاوزه. يطبَّق على نافذة القياس ولا يتوافق مع أفق الاستقرار التحليلي. ضمان الاحتمال يخص النموذج والعينة المستقلة، ولا يعالج خطأ اختيار النموذج أو التوزيع.

## اختيار الخوارزمية

تفحص الطريقة التلقائية المجال الصحيح بالكامل متى سمحت الميزانية. تفكك النماذج الخطية إلى معاملات وتعالجها بحل خطي أو مختلط اختياري أو برؤوس المجالات الصغيرة. تستخدم المسائل الأخرى التطور التفاضلي مع تحسين محلي. الميزانية تحسب نقاط التقييم المختلفة وليست زمن تشغيل أقصى. تقارن المراحل ما قيّمته فعليًا. `certified` لا يصبح صحيحًا لمجرد أن حلًا يبدو جيدًا. يعرض المحرك تحليل المصفوفة الهسية للهدف المكتوب بصيغة التصغير وشروط المثالية والفجوة عند إمكان اشتقاقها. لا يشهد فحص عددي منفرد بصحة النموذج الفيزيائي.

## التوسعة بدوال MATLAB

افتح `CustomODE.m` لمثال دائرة كهربائية. مرّر مقبض دالة موثوقًا في الذاكرة إلى `m.callback`. تستقبل الدالة القرار والثوابت وهيكل متجهات العينات وتعيد هيكل قيم بأسماء المقاييس. استخدم مخرجًا واحدًا لكل تكرار. عند عدم تعريف مدخل عشوائي يفترض المحرك أن الدالة حتمية. لا تولّد عشوائية خفية. يُحفظ اسم الدالة في التصدير ويجب ربطها يدويًا من المصدر الموثوق عند إعادة التشغيل. لا تشغّل المنصة أكوادًا من ملفات JSON. هذا المسار يوسّع الاستخدام لدراسات خارج لغة المعادلات ويحتاج تحققًا خاصًا بكل تطبيق.

## التحقق وإعادة الإنتاج

```matlab
%% Core regression suite including both ECG studies
RunTests
%% Native MATLAB, including the GUI, chart export and ECG graphics
RunTests(true)
```

اجتازت النسخة 1.1 اختبارات الحسابات والواجهة وتصدير الرسوم في MATLAB Online R2026b Update 2. شملت الجولة 15 نموذجًا و55 دراسة و194 اختيارًا للرسوم. يوضّح [سجل التحقق](Verification.txt) نطاق الاختبارات ونتائجها.
%%@EDL:RunTests.m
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
%%@EDL:Start_Here.html
<!DOCTYPE html><html lang="ar" dir="rtl"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>دليل مختبر القرار الهندسي</title><style>body{background:#edf4f4;color:#132e3b;font:17px/1.85 Tahoma,Arial,sans-serif;margin:0}header{background:#0e2c3b;color:white;padding:26px 6vw;border-bottom:5px solid #14ae91;letter-spacing:.15em}nav{display:flex;gap:22px;flex-wrap:wrap;margin:auto;max-width:960px;padding:16px}a{color:#056755}article{background:white;max-width:940px;margin:auto auto 25px;padding:32px 5vw;border-radius:12px}h1{color:#0a635a;font-size:30px;margin:0}h2{font-size:21px;color:#0b5f58;padding-top:20px;border-top:1px solid #deebeb}h3{font-size:18px}table{border-collapse:collapse;width:100%;font-size:15px}td,th{text-align:right;padding:9px;border:1px solid #c8dada}th{background:#e7f4ef}pre,code{direction:ltr;unicode-bidi:isolate;font:14px/1.6 monospace}code{background:#e3f3f2;padding:2px 4px;border-radius:4px}pre{text-align:left;background:#0e2c3b;color:#d6f8ee;padding:16px;overflow:auto;border-radius:10px}pre code{background:none}li{margin:10px 0}p,td{overflow-wrap:anywhere}@media print{article{break-before:page;padding:0}body{font-size:13px;background:white}pre{white-space:pre-wrap}tr,h2{break-inside:avoid}}</style><body><header dir="ltr">ENGINEERING DECISION LAB &nbsp; / &nbsp; MATLAB</header><nav><a href="#part0">دليل الاستخدام</a><a href="#part1">النماذج والتجارب</a><a href="#part2">خريطة المقرر</a><a href="Verification.txt">سجل الاختبارات</a><a href="Example_Report.html">مثال تقرير</a></nav><article id="part0"><h1 id="مختبر-القرار-الهندسي">مختبر القرار الهندسي</h1>
<p><strong>مشروع مقرر <bdi dir="ltr">EE703</bdi></strong><br>
جامعة الملك عبدالعزيز، كلية الهندسة، قسم الهندسة الكهربائية وهندسة الحاسبات<br>
الفصل الدراسي الأول من العام الدراسي <bdi dir="ltr">2026–2027</bdi></p>
<p><strong>إعداد الطالب</strong> حامد محمد العنزي · <strong>الرقم الجامعي</strong> <bdi dir="ltr">2500012</bdi><br>
<strong>أستاذ المقرر</strong> البروفيسور عبدالله أبو صرة · <a dir="ltr" href="https://scholar.google.com/citations?user=jSlvI8YAAAAJ&amp;hl=en">Google Scholar</a></p>
<p lang="en" dir="ltr"><strong>EE703 — Modeling, Simulation and Optimization of ECE Systems</strong><br>
King Abdulaziz University · First semester of the 2026–2027 academic year<br>
Hamed Mohammed Alanazi · Student ID 2500012 · Course instructor Dr. Abdullah Abusorrah</p>
<h2 id="تشغيل-الإصدار-1.3">تشغيل الإصدار 1.3</h2>
<p>للتشغيل من ملف واحد، ارفع <code>EDL_Start_v11.m</code> إلى مجلد مستقل في MATLAB Drive أو افتحه في MATLAB على جهازك. اضغط <strong>Run</strong> لفتح المختبر. يشمل الملف جميع الشفرات والنماذج والدليل. يفكها في مجلد <code>EDL</code> بجواره، ولا يستبدل أي مجلد موجود. إذا حمّلت الحزمة المضغوطة فيكفي فكها وفتح مجلد الإصدار. استخدم إحدى الطريقتين.</p>
<p>لتشغيل اختبارات الحسابات والواجهة والرسوم قبل فتح المختبر، استخدم الأمر التالي من مجلد ملف التشغيل الواحد.</p>
<pre class="matlab"><code>%% Install, run the native regression suite, then open the lab
EDL_Start_v11(&#39;test&#39;)</code></pre>
<p>يعرض سجل الأوامر نتيجة كل مرحلة. يوقف أول خطأ مسار الاختبار ويظهر موضعه. تستخدم الاختبارات ملفات مؤقتة وتتحقق من حفظ الصور وملفات دراسة الحساسية. اختبارات الواجهة تستدعي وظائف عناصر التحكم مباشرة. يلزم فحص مرئي منفصل لتنسيق النص العربي وحوارات النظام ونوافذ تأكيد الإغلاق.</p>
<h2>البداية وإنشاء دراسة من الصفر</h2>
<p>تفتح شاشة البداية دون اختيار مسألة. اضغط بطاقة من النماذج الخمسة عشر للاطلاع على مدخلاتها، أو اختر <strong>إنشاء جديد</strong>. استخدم <strong>الرئيسية</strong> للعودة إلى البطاقات و<strong>متابعة</strong> لاستئناف عملك في الجلسة. افتح <strong>دليل المراحل</strong> للاطلاع على مسار المقرر.</p>
<h3>برمجة خطية بمتغيّرين</h3>
<p>1. اختر <strong>إنشاء مسألة خطية</strong> واكتب عنوانها ووحدات الدراسة. سمِّ المتغيرين وحدد حدودهما. اترك الحد الأعلى فارغًا إذا كان يتحدد بقيود الموارد وحدها.</p>
<p>2. اختر التعظيم أو التصغير وأدخل معامل كل متغير في دالة الهدف. يقبل هذا المسار قيمًا كسرية.</p>
<p>3. أدخل صفًا لكل مورد أو قيد. ضع المعاملين بالترتيب نفسه، ثم العلاقة والطرف الأيمن. لتغيير مورد واحد اكتب الحد البديل في صفه فقط.</p>
<p>4. أدخل قيم الخطة التي تريد اختبارها، أو اتركهما فارغتين. احسب الحل وراجع نقاط تقاطع الحدود التي تجتاز كل القيود، وقيمة الهدف عند كل نقطة. افحص استهلاك الموارد قبل اعتماد خطة ذات قيمة أعلى.</p>
<p>5. افتح الدراسة في المختبر لحفظ النموذج أو تصدير التقرير. يعرض تبويب التحليل حدود المنطقة الممكنة والحل الأمثل والخطة المقترحة. اختر Feasible region للأصل وRevised region للبديل. يعيد <strong>تعديل المسألة</strong> فتح المدخلات الموجّهة. إذا عدّلت صياغة النموذج يدويًا في المحرر العام، يتوقف عرض التحليل الهندسي السابق منعًا لإظهار نتائج قديمة.</p>
<h3>دراسة هندسية عامة</h3>
<p>اختر <strong>إنشاء دراسة عامة</strong> لبناء المعادلات أو دراسة المحاكاة. حدّد القرار والثوابت والمقاييس، ثم راجع الصياغة وانقلها إلى المختبر. استخدم تبويب التحقق لمقارنة حالة بسيطة بحساب يدوي، وتبويب التجارب لتغيير افتراض واحد في كل مرة. تتوفر الأمثلية عند حاجتك إلى البحث عن بديل أفضل.</p>
<h2>تفسير النتائج في الإصدار 1.3</h2>
<p>بعد إكمال الدراسة افتح <strong>النتائج</strong> ثم <strong>تفسير النتائج</strong>. جرّب الأمثلية في النموذج 01. يوضح الشرح سبب اجتياز فنيَّين حد التوافر في اليوم الأول، ومدى قرب النتيجة من الحد عند تغيير الأفق إلى الاستقرار. تُغلق نافذة التفسير عند تغيير المدخلات أو تشغيل دراسة أخرى.</p>
<ul>
<li><strong>الشرح المحلي</strong> يظهر فورًا، من حسابات MATLAB، دون مفتاح أو إنترنت. يشرح القرار والقيود وفواصل الثقة، أو فروق السيناريوهات وحساسية القرار وضوضاء البحث بحسب الدراسة.</li>
<li><strong>OpenRouter</strong> خيار إضافي. راجع الملخص المعروض ثم اضغط <strong>إرسال وطلب التفسير</strong>. عند أول استخدام أدخل <a href="https://openrouter.ai/settings/keys">مفتاحك الشخصي</a> في نافذة خزنة MATLAB. يتيح زر <strong>إدخال المفتاح أو تغييره</strong> استبداله. يُحفظ المفتاح باسم <code>EDL_OPENROUTER_API_KEY</code> في خزنة حسابك على MATLAB Online أو في خزنة جهازك بدءًا من R2024a. للإصدارات الأقدم يمكن إعداد متغير البيئة <code>OPENROUTER_API_KEY</code> خارج المشروع. لا تضع المفتاح في ملفات المشروع أو سجل الأوامر.</li>
<li><strong>MATLAB Copilot</strong> يجهّز النص لتنسخه إلى <strong>Copilot Chat</strong> في حساب يدعم الخدمة. إذا تعذّر النسخ التلقائي، حدّد النص وانسخه يدويًا.</li>
</ul>
<p>يطلب التطبيق التفسير من نماذج مجانية فقط بسقف سعر صفري. إذا كان الرد فارغًا أو ناقصًا أو تعذّر الاتصال، يرسل التطبيق الملخص نفسه تلقائيًا إلى نموذج مجاني مختلف. الحد الأقصى ثلاث محاولات إجمالًا، وقد تُحتسب كل محاولة من حصتك المجانية. تعرض النافذة اسم النموذج ورقم المحاولة. يتوقف التبديل عند رفض المفتاح أو نفاد الحصة أو الإبلاغ عن تكلفة. قد تتغير النماذج وحصص الاستخدام، ويظل الشرح المحلي متاحًا عند تعذّر الخدمة. يُرسل النص المعروض إلى OpenRouter ومزوّد النموذج عند الطلب فقط. تجنّب مشاركة أرقام سرية. لا يُضاف رد المساعد إلى تقرير الحسابات. راجع الأرقام في التقرير قبل اعتماد الاستنتاج.</p>
<p>عند مشاركة المجلد يحصل المستلم على الشرح المحلي تلقائيًا. لكل مستخدم مفتاحه الخاص إذا أراد التفسير الخارجي.</p>
<h2 id="ابدأ-من-هنا">ابدأ من هنا</h2>
<p>افتح المجلد الذي يحتوي على <code>EngineeringDecisionLab.m</code> في MATLAB وشغّل اسم الدالة. اترك مجلدَي <code>+edl</code> و<code>models</code> في مكانيهما. يستهدف الكود إصدار R2022b أو أحدث. نستخدم أدوات الأمثلية الاختيارية إذا وجدها، وله طرق بديلة في MATLAB الأساسي.</p>
<pre class="matlab"><code>%% Launch the desktop application
EngineeringDecisionLab</code></pre>
<p>لأول تجربة اختر نموذج أجهزة تخطيط القلب ثم اضغط <strong>الأمثلية</strong>. في النتائج اقرأ القرار والهامش والفرق بين متوسط العينة والقيمة التحليلية. افتح <strong>التحليل</strong> لتغيير المقياس والرسم. في تبويب الأمثلية بدّل أفق القرار من <code>window</code> إلى <code>steady</code> وأعد التشغيل. يتغير القرار من فنيين إلى ثلاثة لأن حالة البداية السليمة ترفع التوافر في اليوم الأول. عند المستهدف نفسه يتحقق الاستقرار مع فنيين إذا انخفض متوسط الإصلاح إلى 1.961950798 ساعة أو أقل ضمن الافتراضات المحددة.</p>
<p><strong>لا تخلط بين أسئلة القرار الثلاثة.</strong> نموذج 15 يقلّل التكلفة المتوقعة في الاستقرار من دون قيد خدمة. نموذج 01 يقلّل طاقم الصيانة المشروط بمتوسط التوافر. اشتراط النجاح في نسبة محددة من الأيام يحتاج قيدًا احتماليًا. هذه أسئلة مختلفة حتى مع تطابق معدلات الأعطال والإصلاحات.</p>
<h2 id="الواجهة-ومسار-العمل">الواجهة ومسار العمل</h2>
<ol type="1">
<li><strong>النموذج</strong>. اختر مثالًا مشابهًا أو افتح القالب المصغّر. زر جدول القيم والحدود يتيح تعديل الثوابت وقيم البداية ومجال القرار. الحقول المركبة قابلة للتحرير بصيغة JSON. عرّف الوحدات بوضوح لأن المحرك لا يحوّلها تلقائيًا.</li>
<li><strong>المحاكاة</strong>. اترك المصفوفة والأحداث فارغتين للمعادلات المباشرة. استخدم مصفوفة للخطوات المنتظمة، أو أحداثًا لحظة تغيّر حالة النظام. تُعرّف الحالة بالزوج [قيمة البداية، الحد الأعلى] وحدها الأدنى صفر.</li>
<li><strong>التحقق</strong>. أظهر الصياغة الرياضية أولًا. اكتب توقعك اليدوي، ثم افحص الساعات والتحديثات في مسار القيم الأساسية. ضع مرجعًا رقميًا لكل مقياس متاح ووثّق مصدره وأفقه. الملاحظات تنتقل للتقرير. مقارنة مرجع تحليلي تفحص التنفيذ فقط. التحقق الميداني يحتاج قياسات مستقلة.</li>
<li><strong>التجارب</strong>. قارن سيناريوهات ثابتة بأول صف. يمكن تعديل القرارات والثوابت عبر <code>values</code> وأزمنة القياس والإحماء وعدد الخطوات في حقول السيناريو. لا تُستبعد القيم المخالفة لقيد التحسين من التجارب. جرّب تصميم الإحماء الآلي في نموذج الأحداث. تبدأ الخطة الأولى بالنافذة الأصلية، وتضيف الثانية نافذة إحماء، وتضاعف الثالثة طول القياس. لا تستبعد البداية إن كان السؤال عن اليوم الأول.</li>
<li><strong>التحليل</strong>. اختر المخرج. الرسوم تشمل التقارب والتوزيع والمسار وتاريخ البحث والبدائل وفروق التجارب وفق نوع الدراسة. اختر «دراسة ضوضاء البحث» في نموذج المخزون لتكرار البحث ببذور وأحجام عينات مختلفة. قارن القرار والقيود وكلفة الحساب. إذا ظهر <code>analytic=true</code> استُخدمت قيمة تحليلية في القرار.</li>
<li><strong>الأمثلية</strong>. حدّد اتجاه الهدف، القيود والميزانية. النتيجة التشخيصية غير المستوفية لا تصلح توصية. ارفع الميزانية وغيّر البذور للمسائل التقريبية. لا يؤكد فشل البحث المحدود استحالة الحل.</li>
<li><strong>النتائج</strong>. احتفظ بنسخة النموذج بزر الحفظ. زر التصدير ينشئ مجلدًا منفصلًا يتضمن التقرير القابل للطباعة، النموذج، النتائج التفصيلية، بيانات CSV والرسم الحالي عند التشغيل من الواجهة. ملف MAT يحفظ العينات والبيانات الرقمية بما فيها اللانهاية. JSON يمثّلها بقيمة null. إعادة الاستيراد تحمل تعريف النموذج وتعيد الحساب، فلا تستبدلها بأرشفة النتيجة الأصلية.</li>
</ol>
<h2 id="تشغيل-الدراسات-دون-الواجهة">تشغيل الدراسات دون الواجهة</h2>
<pre class="matlab"><code>%% Fixed evaluation, transient and stationary optimization
m = edl.model(1);
baseline = edl.solve(m,&#39;evaluate&#39;);
day = edl.solve(m);
m.horizon = &#39;steady&#39;;
longRun = edl.solve(m);
disp(day.result.x)
disp(longRun.result.x)

%% Sensitivity and threshold sweep, with full reoptimization
repair = edl.sweep(m,&#39;repair&#39;,[1.8 1.9 1.96195 2 2.1]);
limits = edl.sweep(m,&#39;threshold&#39;,[.75 .80 .812 .99]);

%% Compare using common random numbers and paired differences
s = edl.model(2);
s.paired = true;
plans = edl.solve(s,&#39;compare&#39;);

%% Search noise: replications, seeds, evaluation budgets
study = edl.noise(edl.model(12),[100 500 2000],[703 806 914],[60 240]);
path = edl.exportRun(study,pwd);

%% Original coursework and standalone sensitivity analysis
week11 = ECG_Week11(false);
week12 = ECG_Week12(false);
outDir = ECG_Sensitivity();

%% Custom MATLAB function with ode45
rc = CustomODE();</code></pre>
<p>لاستكشاف المفاضلة بين هدفين، غيّر حد المؤشر الثاني باستخدام <code>edl.sweep</code> وقارن الحلول المستوفية. هذه عينة من المفاضلات ولا تثبت اكتمال جبهة باريتو. يغيّر المسح ثابتًا واحدًا أو حدًا واحدًا في كل مرة. إذا تغيّر حجم الأسطول حدّث كذلك سقف الحالة ومجال الفنيين أو استخدم دالة حساسية الأجهزة المرفقة.</p>
<h2 id="مثال-جديد-من-الصفر">مثال جديد من الصفر</h2>
<p>نموذج طاقة بسيط يصغّر عدد وحدات التخزين باشتراط تغطية 95٪ من حالات الطلب. مقدار التغطية الاسمي 95٪ يختلف عن مستوى الثقة المستخدم لتقدير الاحتمال. يجب أن تكفي العينة للتحقق من الشرط.</p>
<pre class="matlab"><code>%% Storage sizing with a probability requirement
p = struct();
p.title = &#39;Storage sizing&#39;;
p.variables.units = {1,12,&#39;int&#39;};
p.constants.capacity = 10;
p.random.demand = {&#39;uniform&#39;,50,100};
p.metrics.reserve = &#39;units*capacity-demand&#39;;
p.objective = &#39;units&#39;;
p.sense = &#39;min&#39;;
p.chance = struct(&#39;metric&#39;,&#39;reserve&#39;,&#39;cutoff&#39;,0,&#39;sense&#39;,&#39;max&#39;,&#39;required&#39;,.95);
p.runs = 4000;
p.seed = 703;
p = edl.model(p);
z = edl.solve(p);
assert(z.feasible &amp;&amp; z.result.x.units==10)
disp(z.result.probability)
edl.writeText(&#39;Storage.json&#39;,edl.encode(p));</code></pre>
<h2 id="لغة-النماذج">لغة النماذج</h2>
<ul>
<li>الأسماء معرّفات MATLAB إنجليزية فريدة. تجنب أسماء الدوال المحجوزة. اكتب القيم بين علامتي اقتباس عند تعريف تعبير نصي في JSON. المدخلات العشوائية مستقلة وتُسحب مرة لكل تكرار. لبناء ارتباطات استخدم دالة خارجية أو مدخلًا مشتركًا صريحًا.</li>
<li>العمليات المدعومة هي <code>+ - * / ^ ** &lt; &gt; &lt;= &gt;= == !=</code> والدوال <code>abs sqrt exp log sin cos min max round floor ceil where</code>. تُطبّق العمليات على العناصر. تقبل min وmax وسيطين. تُقيَّم فروع where كلها، لذلك لا تستخدمها لإخفاء قسمة على صفر. المعادلات تمر بمحلل محدود دون eval.</li>
<li>التعريفات العشوائية هي <code>["uniform",a,b]</code> و<code>["normal",mean,sd]</code> و<code>["exp",mean,0]</code> و<code>["weibull",shape,scale]</code>. وسيط ساعة الحدث الأسي معدل وقوع، بعكس متوسط المدخل العشوائي الأسي. ساعة ويبل تستخدم القيمة كمقياس و<code>shape</code> للشكل.</li>
<li>مقاييس المخرجات تُحسب من المدخلات والقرارات والحالة. لا تجعل مقياسًا يعتمد على مقياس آخر. في الهدف والقيود تمثل أسماء المخرجات متوسطاتها. إذا كان المطلوب متوسط الخسارة التربيعية، عرّف المربع داخل المقياس.</li>
<li>في حالة ماركوف المتقطع يُستخدم المتغير <code>state</code> وفهرسة تبدأ بصفر. المخرج هو مكافأة نهاية الخطوات. في الأحداث المخرج متوسط زمني على نافذة نصف مفتوحة. أي حالة ابتدائية عشوائية أو اعتماد زمني خاص يحتاج تمثيلًا مناسبًا.</li>
<li>يكتشف المحرك سلاسل ماركوف المستمرة عندما تكون الساعات أسية والحالات أعدادًا صحيحة ولا توجد معلمات عشوائية أخرى. يبني المولد حتى 128 حالة قابلة للوصول. حساب الاستقرار يحتاج توزيعًا وحيدًا وحلًا مستقرًا عدديًا. عند عدم توافره يبقى تقدير النافذة ممكنًا، ويُرفض طلب الاستقرار. الحد الأقصى لمصفوفة ماركوف المتقطعة 256 حالة. توجد حدود عمل وذاكرة للمسارات الكبيرة.</li>
<li>في نموذج الأحداث العام تحتفظ ساعة الحدث الثابت أو ويبل بزمنها المتبقي ما دامت مفعلة. تُلغى عند التعطيل وتبدأ من جديد بعد التفعيل. عند التعادل يتقدم الحدث السابق في القائمة وتُراجع الشروط، وجميع تعيينات الحدث الواحد تقرأ الحالة السابقة. النماذج التي تتطلب تزامنًا ذريًا تحتاج حدثًا مشتركًا.</li>
<li>تُقبل القيود <code>&gt;=</code> و<code>&lt;=</code> و<code>==</code> أو هامش عددي مطلوب ألا يقل عن صفر. يُطبَّق هامش السماح العددي العادي على القيود العامة، والحد الثاني يستخدم سماحة الفاصلة العائمة فقط. اختَر وحدات تجعل السماحة ملائمة. حافظ على مجال صالح للمعادلات في كل نقاط البحث.</li>
</ul>
<h2 id="الدقة-والمنهجية">الدقة والمنهجية</h2>
<p>المحرك يستخدم بذرة مشتركة أثناء البحث ثم يتحقق ببذرة أخرى. في التجارب المستقلة يستخدم فواصل ويلش. عند اختيار الاقتران تُستخدم فروق المسارات ذات المؤشرات المتناظرة. تصحيح بونفيروني يغطي بدائل المخرج الواحد. الفواصل الأخرى نقطية. التقديرات تعتمد استقلال التكرارات، وقد تكون تقريبية للتوزيعات غير الطبيعية. إذا كانت العينة ثابتة لا يُعد عرض الصفر دليلًا على انعدام المخاطر. أعِد التجربة ببذور جديدة عند اتخاذ قرارات متقاربة. إعادة استخدام العينة للتحقق المتكرر تضعف تفسيرها كتحقق مستقل.</p>
<p>خيار <code>sequential</code> يوقف تجربة تخطيطية عند دقة محددة أو بلوغ السقف، ثم يولّد عينة مستقلة بالحجم المختار للاستدلال النهائي. لا يضمن ذلك بلوغ الدقة في العينة النهائية. افحص <code>pilot.precisionMet</code>. لحدود صالحة معلومة مسبقًا أدخل مجال المخرج فتستخدم خطة التوقف حد هوفدينغ مع توزيع الخطأ على مرات الفحص. دون مجال يُستخدم فاصل t تقريبي مع التصحيح. الفاصل النهائي المعتاد يخص عينة التحقق المستقلة.</p>
<pre class="matlab"><code>%% Bounded pilot for shortage probability
m = edl.model(2);
m.stopping = struct(&#39;mode&#39;,&#39;sequential&#39;,&#39;metric&#39;,&#39;risk&#39;,...
    &#39;batch&#39;,500,&#39;maxRuns&#39;,20000,&#39;range&#39;,[0 1]);
m.precision = .02;
o = edl.solve(m);
disp(o.pilot)</code></pre>
<p>القيد الاحتمالي يستخدم الحد الأدنى الأحادي بطريقة كلوبّر وبيرسون لنسبة التكرارات المحققة للشرط. <code>sense=max</code> تعني بلوغ الحد أو تخطيه، و<code>min</code> تعني عدم تجاوزه. يطبَّق على نافذة القياس ولا يتوافق مع أفق الاستقرار التحليلي. ضمان الاحتمال يخص النموذج والعينة المستقلة، ولا يعالج خطأ اختيار النموذج أو التوزيع.</p>
<h2 id="اختيار-الخوارزمية">اختيار الخوارزمية</h2>
<p>تفحص الطريقة التلقائية المجال الصحيح بالكامل متى سمحت الميزانية. تفكك النماذج الخطية إلى معاملات وتعالجها بحل خطي أو مختلط اختياري أو برؤوس المجالات الصغيرة. تستخدم المسائل الأخرى التطور التفاضلي مع تحسين محلي. الميزانية تحسب نقاط التقييم المختلفة وليست زمن تشغيل أقصى. تقارن المراحل ما قيّمته فعليًا. <code>certified</code> لا يصبح صحيحًا لمجرد أن حلًا يبدو جيدًا. يعرض المحرك تحليل المصفوفة الهسية للهدف المكتوب بصيغة التصغير وشروط المثالية والفجوة عند إمكان اشتقاقها. لا يشهد فحص عددي منفرد بصحة النموذج الفيزيائي.</p>
<h2 id="التوسعة-بدوال-matlab">التوسعة بدوال MATLAB</h2>
<p>افتح <code>CustomODE.m</code> لمثال دائرة كهربائية. مرّر مقبض دالة موثوقًا في الذاكرة إلى <code>m.callback</code>. تستقبل الدالة القرار والثوابت وهيكل متجهات العينات وتعيد هيكل قيم بأسماء المقاييس. استخدم مخرجًا واحدًا لكل تكرار. عند عدم تعريف مدخل عشوائي يفترض المحرك أن الدالة حتمية. لا تولّد عشوائية خفية. يُحفظ اسم الدالة في التصدير ويجب ربطها يدويًا من المصدر الموثوق عند إعادة التشغيل. لا تشغّل المنصة أكوادًا من ملفات JSON. هذا المسار يوسّع الاستخدام لدراسات خارج لغة المعادلات ويحتاج تحققًا خاصًا بكل تطبيق.</p>
<h2 id="التحقق-وإعادة-الإنتاج">التحقق وإعادة الإنتاج</h2>
<pre class="matlab"><code>%% Core regression suite including both ECG studies
RunTests
%% Native MATLAB, including the GUI, chart export and ECG graphics
RunTests(true)</code></pre>
<p>اجتازت النسخة 1.1 اختبارات الحسابات والواجهة وتصدير الرسوم في MATLAB Online R2026b Update 2. شملت الجولة 15 نموذجًا و55 دراسة و194 اختيارًا للرسوم. يوضّح <a href="Verification.txt">سجل التحقق</a> نطاق الاختبارات ونتائجها.</p>
</article><article id="part1"><h1 id="دليل-النماذج-والتجارب">دليل النماذج والتجارب</h1>
<p>ابدأ من مسألة تشبه <strong>طريقة عمل نظامك</strong>. إذا تغيّرت الحالة عند وقوع حدث، فاختر نموذج أحداث. إذا تحدّثت الحالة عند فواصل منتظمة بمصفوفة احتمالات، فاختر نموذج ماركوف. إذا كانت كل تجربة تعطي ناتجًا مباشرة من مدخلات ثابتة أو عشوائية، فاختر نموذج المعادلات. احفظ نسخة مستقلة قبل تخصيص المثال.</p>
<h2 id="اختيار-نقطة-البداية">اختيار نقطة البداية</h2>
<table>
<colgroup>
<col style="width: 33%" />
<col style="width: 33%" />
<col style="width: 33%" />
</colgroup>
<thead>
<tr class="header">
<th>الملف داخل مجلد <code>models</code></th>
<th>متى أستخدمه؟</th>
<th>فحص مرجعي للمدخلات الأصلية</th>
</tr>
</thead>
<tbody>
<tr class="odd">
<td><a href="models/01_ECG.json">01_ECG.json</a></td>
<td>أعطال وإصلاحات وموارد صيانة مشتركة</td>
<td>فنيان لأول 24 ساعة، وثلاثة للاستقرار عند هدف 80٪</td>
</tr>
<tr class="even">
<td><a href="models/02_Solar.json">02_Solar.json</a></td>
<td>معادلة مدخلها عشوائي وقيد على المتوسط</td>
<td>لوحان، متوسط هامش نظري 130 واط مع احتمال عجز 29.6875٪</td>
</tr>
<tr class="odd">
<td><a href="models/03_Router.json">03_Router.json</a></td>
<td>طابور محدود بسعة صحيحة</td>
<td>4 أماكن لأول 24 وحدة زمن و5 للاستقرار</td>
</tr>
<tr class="even">
<td><a href="models/04_Markov.json">04_Markov.json</a></td>
<td>انتقالات عشوائية على خطوات متقطعة</td>
<td>احتمال التشغيل النهائي بعد 24 خطوة نحو 0.800000012</td>
</tr>
<tr class="odd">
<td><a href="models/05_Dispatch.json">05_Dispatch.json</a></td>
<td>تكلفة تربيعية وقرارات مستمرة</td>
<td>إنتاج 66.667 و33.333 بتكلفة 6666.667 تقريبًا</td>
</tr>
<tr class="even">
<td><a href="models/06_Weibull.json">06_Weibull.json</a></td>
<td>ساعة عطل غير أسية وإصلاح محدد المدة</td>
<td>متوسط زمن التشغيل النظري 7.222 ساعة تقريبًا</td>
</tr>
<tr class="odd">
<td><a href="models/07_iPhone16.json">07_iPhone16.json</a></td>
<td>اختيار بديل من منحنيات تجريبية</td>
<td>ملف 35 واط يعطي 48 دقيقة</td>
</tr>
<tr class="even">
<td><a href="models/08_iPhone17.json">08_iPhone17.json</a></td>
<td>بدائل متعادلة</td>
<td>ملفا 40 و70 واط يعطيان 33 دقيقة لكل منهما</td>
</tr>
<tr class="odd">
<td><a href="models/09_iPhone18.json">09_iPhone18.json</a></td>
<td>مقارنة القدرة الاسمية بزمن الشحن</td>
<td>ملف 40 واط يعطي 24 دقيقة</td>
</tr>
<tr class="even">
<td><a href="models/10_Linear.json">10_Linear.json</a></td>
<td>برمجة خطية بموارد محدودة</td>
<td>الكميتان 6 و4 والتكلفة 38</td>
</tr>
<tr class="odd">
<td><a href="models/11_Mixed.json">11_Mixed.json</a></td>
<td>قرارات صحيحة ومستمرة في مسألة خطية</td>
<td>3 خوادم محلية و4 وحدات مستأجرة بتكلفة 100</td>
</tr>
<tr class="even">
<td><a href="models/12_Inventory.json">12_Inventory.json</a></td>
<td>تكلفة متوقعة تحت طلب عشوائي</td>
<td>الأمثل النظري 110 وحدات والخسارة المتوقعة 15</td>
</tr>
<tr class="odd">
<td><a href="models/13_GSMP.json">13_GSMP.json</a></td>
<td>ساعات متنافسة ومكوّنات تتغير بصورة مستقلة</td>
<td>توافر المكوّن الأول يساوي 15/21 في كل مسار</td>
</tr>
<tr class="even">
<td><a href="models/14_Template.json">14_Template.json</a></td>
<td>إعداد تجربة جديدة من أصغر مثال قابل للتشغيل</td>
<td>القرار 5 والخسارة صفر</td>
</tr>
<tr class="odd">
<td><a href="models/15_ECGCost.json">15_ECGCost.json</a></td>
<td>تكلفة طاقم الإصلاح والتعطل في الاستقرار</td>
<td>فني واحد وتكلفة 179.507 ريال للساعة</td>
</tr>
</tbody>
</table>
<p>هذه الفحوص خاصة بالقيَم الافتراضية. قارن التقديرات العشوائية بمرجعها مع مراعاة خطأ المعاينة. لا تتوقع أن تطابق عيّنة محدودة المتوسط النظري بالضبط.</p>
<h2 id="نقل-مسألة-جديدة-إلى-المختبر">نقل مسألة جديدة إلى المختبر</h2>
<ol type="1">
<li>اكتب السؤال بحيث يحدد المخرج، وأفق القياس، والقرار الذي تملكه. ضع حدود النظام في <code>description</code>، والافتراضات في <code>assumptions</code>، والوحدات في <code>units</code>، والقانون في <code>laws</code>.</li>
<li>ضع المعطيات المعروفة في <code>constants</code>، والعشوائية في <code>random</code>، وما تختاره في <code>variables</code>. مثال تعريف القرار الصحيح هو <code>"k": [1,3,"int"]</code>. استخدم <code>"real"</code> للقيم المستمرة. احرص على فرادة أسماء المدخلات والحالات والمخرجات.</li>
<li>عرّف المخرجات في <code>metrics</code> ثم اختر <code>objective</code> واتجاهه <code>sense</code>. في النموذج العشوائي، ضع خسارة التجربة نفسها ضمن المخرجات ليحسب المحرك متوسطها. مربع متوسط الخطأ يختلف عادة عن متوسط مربع الخطأ.</li>
<li>أضف القيود مثل <code>x+y&gt;=demand</code>. إذا كتبت <code>x+y-demand</code> فشرط القبول هو أن تكون قيمته غير سالبة. عند وضع حد ثانٍ، استخدم <code>objective2</code> و<code>threshold</code> مع <code>sense2="max"</code> لحد أدنى أو <code>sense2="min"</code> لحد أعلى.</li>
<li>اضبط <code>baseline</code> لقرار مرجعي ثابت وابدأ به قائمة <code>scenarios</code>. أعد تسمية مفاتيح القرارات في كليهما عند تغيير أسماء المتغيرات. راجع المخرجات لكل بديل قبل إطلاق البحث.</li>
<li>ضع في <code>validation</code> اختبارًا يمكن إجراؤه مستقلًا. احذف أي مرجع من المثال لم يعد يطابق مسألتك. افحص حساسية القرار لتغيير افتراض جوهري، واحتفظ ببيانات تحقق مستقلة إذا أردت تطبيقه ميدانيًا.</li>
</ol>
<h2 id="تجارب-تكشف-أخطاء-تفسير-النتائج">تجارب تكشف أخطاء تفسير النتائج</h2>
<h3 id="التوافر-في-يوم-التشغيل-الأول">1. التوافر في يوم التشغيل الأول</h3>
<p>في نموذج الصيانة، ابدأ بفنيين وثلاثة أجهزة سليمة. عند تعطل جهاز واحد من ثلاثة، يصبح معدل العطل التالي 2/8 ومعدل إتمام الإصلاح 1/2 لكل ساعة. احتمال أن يكون الحدث التالي إصلاحًا هو 2/3. قارن ذلك بصف الحالة 1 من مصفوفة المعدلات. عند تغيير عدد الأجهزة، حدّث الحد الأعلى للحالة <code>down</code> ومجال الفنيين والسيناريوهات.</p>
<p>يتحقق هدف متوسط التوافر لدى فنيين في اليوم الأول لأن البداية خالية من الأعطال. في الاستقرار يصبح المتوسط نحو 79.6813٪. عند تثبيت عدد الأجهزة ومتوسط عمر التشغيل يمكن اختبار حد زمن الإصلاح البالغ 1.96195 ساعة تقريبًا. افصل أثر تغيّر زمن الإصلاح عن أثر تغيير مدة القياس.</p>
<p>شغّل <code>s = ECG_Week12(false)</code> لتجربة 50 ألف تكرار لكل بديل في الأسبوع الثاني عشر، أو استبدل <code>false</code> بـ<code>true</code> لفتح الرسم. تعيد التجربة استخدام أول 1000 ثم 10000 ثم 50000 تكرار من المسار الحسابي لكل بديل. فترات الثقة عند هذه النقاط منفردة، وتتشارك عينات متداخلة. تعرض <code>s.summary</code> نتائج البدائل، وتوضح <code>s.summaryColumns</code> أسماء الأعمدة. يعرض <code>s.staff(2).checkpoints</code> تطور تقديرات الفنيين و<code>s.boundaries</code> حدود القرار عند تغيير العدد والهدف. احتفظ بالفرق بين تلبية متوسط التوافر وبين نسبة الأيام التي حقق فيها النظام 80٪ على الأقل. يبدأ كل يوم محاكى بأجهزة سليمة مستقلة عن تكرارات الأيام الأخرى.</p>
<h3 id="موثوقية-المورد-ومتوسط-الإنتاج">2. موثوقية المورد ومتوسط الإنتاج</h3>
<p>في نموذج الطاقة، التوليد عند لوحين يساوي 0.8 مضروبًا في الإشعاع. يظهر العجز إذا انخفض الإشعاع عن 437.5. تحت التوزيع المنتظم المفترض يكون احتمال العجز <code>(437.5−200)/800</code>. أضف القيد <code>risk&lt;=0.05</code> إلى قيد الهامش وقارن القرارين. نظريًا يتطلب الحد الجديد أربعة ألواح. راجع دقة تقدير الخطر، خصوصًا إذا لم ترصد أي حالة عجز في عينة صغيرة.</p>
<h3 id="القرار-الأمثل-تحت-ضوضاء-المحاكاة">3. القرار الأمثل تحت ضوضاء المحاكاة</h3>
<p>في نموذج المخزون، معامل العجز 3 ومعامل الفائض 1. النسبة الحرجة <code>3/(3+1)=0.75</code> تضع الحل عند المئين 75 للطلب. مع التوزيع المنتظم يكون القرار 110. تبلغ الخسارة المتوقعة عند 109 وعند 111 مقدار 15.05، بفارق 0.05 فقط عن الحل. غيّر عدد التكرارات والبذرة وسجّل القرار والكلفة في كل تشغيل. قد تكون الخسارة المقدرة مستقرة بينما يتغير ترتيب البدائل.</p>
<h3 id="ذاكرة-ساعات-الأحداث">4. ذاكرة ساعات الأحداث</h3>
<p>في النموذج 13، يعمل المكوّن الأول خمس ساعات ويتوقف ساعتين. إذا تعطّل الثاني عند الساعة 3، يتبقى ساعتان لتعطل الأول. تتبع الساعة الأولى بعد الحدث وتحقق من أنها لا تبدأ خمس ساعات جديدة. على النافذة من صفر حتى 21 ساعة، تتكرر ثلاث دورات للمكوّن الأول. يجب أن تتحقق أيضًا هوية <code>series + parallel = upA + upB</code> لكل مسار. الحدث عند نهاية القياس لا يضيف مساحة زمنية إلى المتوسط.</p>
<h2 id="مصدر-الأمثلة-وحدود-الاستدلال">مصدر الأمثلة وحدود الاستدلال</h2>
<p>تطابق النماذج من 01 إلى 06 معادلات <a href="https://github.com/DrHMAlanazi/ee703-output/blob/main/cases.json">الأمثلة الأصلية</a>. أضيفت شروح وسيناريوهات وقيمة شكل محايدة يتجاهلها المؤقت الثابت في المثال 06. نماذج 10 إلى 14 تمارين إضافية بمدخلات افتراضية.</p>
<p>تستخدم النماذج من 07 إلى 09 أرقام <a href="https://github.com/DrHMAlanazi/ee703-output/blob/main/charging.js">ملف الشحن في المشروع</a>. جرى نقل الروابط والأوقات كما وردت فيه، دون تدقيق خارجي مستقل. يعرض <code>profileData</code> صفًا لكل بديل حسب <code>profileColumns</code>. تحفظ <code>sourceLinks</code> الروابط المنقولة. المعادلات في <code>metrics</code> تضم الأرقام نفسها صراحة، لذلك يلزم تحديثها عند تغيير الجدول. استخدم <code>soc_start</code> و<code>soc_target</code> ككسرين بين 0.20 و0.80، مع فارق لا يقل عن 0.001.</p>
<p>زمن الشحن هو فرق وقتين من دورة متصلة باستيفاء خطي على جانبي 50٪. وقت 20٪ للطراز 17 تقديري. بيانات الطراز 16 تأتي من اختبارين مختلفين. فرق دقيقة أو دقيقتين بين القياسات يحتاج تجارب مكررة قبل ترجيح شاحن على آخر. عند التعادل يمكن إدراج التكلفة أو خاصية أخرى كمعيار موثّق إضافي.</p>
</article><article id="part2"><h1 id="خريطة-المقرر-وأدلة-التحقق">خريطة المقرر وأدلة التحقق</h1>
<p>تربط هذه الخريطة نطاق المقرر في الصفحة الأولى من خطة EE703 بأنشطة الأسابيع في الصفحة الثانية. المعيار هنا ما يمكن للطالب تنفيذه وتفسيره. الامتحانان في الأسبوعين 7 و13 يبقيان تقييمين مستقلين.</p>
<table>
<colgroup>
<col style="width: 33%" />
<col style="width: 33%" />
<col style="width: 33%" />
</colgroup>
<thead>
<tr class="header">
<th>الأسبوع</th>
<th>التطبيق</th>
<th>دليل يراجع قبل الدفاع عن القرار</th>
</tr>
</thead>
<tbody>
<tr class="odd">
<td>1</td>
<td>صياغة القانون والحدود والمدخلات والقرارات والوحدات</td>
<td>تبويب التحقق يعرض الصياغة من المعادلات الفعلية. راجع اتساق الأبعاد وحدود التعميم بنفسك.</td>
</tr>
<tr class="even">
<td>2</td>
<td>توليد العينات ومقارنة التوزيع النظري بالتجريبي</td>
<td>راجع المتوسط والانحراف وفرق دالة التوزيع وإحصاء كولموغوروف وقيمة الاحتمال التقريبية والارتباط المتأخر. لا يثبت اختبار واحد جودة المولد.</td>
</tr>
<tr class="odd">
<td>3</td>
<td>مونت كارلو في الطاقة والمخزون</td>
<td>افحص فاصل الثقة وحجم العينة والزمن. نقاط التقارب بادئات عينة مشتركة وليست تجارب مستقلة.</td>
</tr>
<tr class="even">
<td>4</td>
<td>سلسلة زمن متقطع وسلسلة زمن مستمر</td>
<td>قارن الاحتمالات النظرية والتجريبية. فرّق بين احتمال التشغيل النهائي ومتوسط التشغيل عبر الوقت.</td>
</tr>
<tr class="odd">
<td>5</td>
<td>محاكاة الأحداث المتقطعة</td>
<td>احسب المسار اليدوي أدناه، ثم افحص القائمة الزمنية والحالتين قبل الحدث وبعده.</td>
</tr>
<tr class="even">
<td>6</td>
<td>تمثيل العمليات شبه الماركوفيّة المعممة</td>
<td>افحص النموذج 13. وثّق فضاء الحالات والأحداث وشروط التفعيل والساعات والانتقالات وقواعد إعادة الضبط.</td>
</tr>
<tr class="odd">
<td>8</td>
<td>الإحماء والطول والتكرار والتوقف</td>
<td>قارن نوافذ القياس ونتيجة العينة المستقلة مع دقة التجربة التخطيطية. لا تجعل الإحماء يغيّر السؤال دون توثيق.</td>
</tr>
<tr class="even">
<td>9</td>
<td>تصنيف المجال والهدف والقيود</td>
<td>افحص مؤشرات البنية والحدود والهوامش. يمكن أن تكون قيود المعادلات خطية حتى لو كان الهدف تربيعيًا.</td>
</tr>
<tr class="odd">
<td>10</td>
<td>مقارنة طرق حتمية</td>
<td>نماذج 05 و10 و11. قارن الحل بالاشتقاق اليدوي، وأعد تجربة 05 بطريقتي de وhybrid بميزانية متساوية.</td>
</tr>
<tr class="even">
<td>11</td>
<td>أمثلية عشوائية</td>
<td>قارن التكلفة الاستقرارية بالعينات المقترنة في ECG_Week11. ثم استخدم ضوضاء البحث في نموذج المخزون لمعرفة استقرار ترتيب الحلول.</td>
</tr>
<tr class="odd">
<td>12</td>
<td>القرار المتكامل</td>
<td>حل ECG_Week12 ثم غيّر افتراضًا واحدًا في نموذج 01. وثّق سبب اختلاف أفق القرار، وادعم النتيجة بالتحليل الإحصائي والحساسية.</td>
</tr>
</tbody>
</table>
<h2 id="تتبع-يدوي-يمكن-فحصه">تتبّع يدوي يمكن فحصه</h2>
<p>افترض ساعتين مستقلتين مؤقتتَين بزمن ثابت 2 و5، وكل منهما تتوقف بعد وقوع حدثها. البداية عند (0،0). عند الزمن 2 تصبح الحالة (1،0) ويتبقى للثانية 3. عند الزمن 5 تصبح (1،1). حتى الزمن 6 قضى النظام وحدة واحدة في هذه الحالة، فيكون متوسط حاصل ضرب المؤشرين 1/6. إذا بدأ القياس بعد إحماء 5 واستمر وحدة واحدة أصبح المتوسط 1. اختبارات <code>edl.simTests</code> تفحص الحالتين، بما فيهما خطأ إعادة ضبط الساعة الثانية.</p>
<h2 id="تحقق-تحليلي-مستقل">تحقق تحليلي مستقل</h2>
<p>في مسألة الحمل ذات التكلفة التربيعية، الطلب 100 والأسعار الحدّية موجبة عند الحل. عند الحد النشط يكون y مساوياً 100 ناقص x. مشتقة التكلفة المختزلة 6x−400. جذرها 200/3 ومشتقتها الثانية 6 موجبة. افحص المصفوفة الهسية وشروط المثالية في <code>o.search.theory</code> وقارن الناتج العددي. في نموذج الشحن لا تخلط بين الاستيفاء والتنبؤ التجريبي ببديل غير مقاس.</p>
<h2 id="أساس-النقل">أساس النقل</h2>
<ul>
<li><a href="https://github.com/DrHMAlanazi/ee703-output">المستودع</a> وملفات المحرك والحالات والتجارب والشحن. أُعيدت كتابة الحسابات في MATLAB. أدوات الحل والتوقيت وسلاسل الأرقام وواجهة الاستخدام قد تختلف عن تطبيق الويب.</li>
<li>تقرير الأسبوع 11 عن تقليل تكلفة إصلاح ثلاثة أجهزة، وتقرير الأسبوع 12 عن التوافر خلال 24 ساعة وفي الاستقرار. استخدمنا الإعدادات والأهداف والتكرارات، وأُعيدت الحسابات دون نسخ نتائج المحاكاة السابقة.</li>
<li>أُدرجت نسخة مكيّفة من دراسة ECG_Sensitivity السابقة مع عزل المتغيرات والرسوم ومجلد المخرجات عن عمل المستخدم.</li>
<li>أمثلة المجال تعليمية. تقويم الملاءمة الواقعية يحتاج معايرة بالبيانات وفحوصًا مستقلة. لا يوجد تقييم نهائي آلي أو ضمان بأن كل نظام يمكن تمثيله بدقة.</li>
</ul>
<p>إصدارات ملفات المصدر عند المطابقة</p>
<pre><code>engine.py   2f28eca2f109fb854a823bbf54071897377e63dd
cases.json   9ad14bafcd30e09c87ce0a820b0bb4ea10118d96
experiments.py   f39c28416ae863cab878586ed0d34cb8e92a9995
charging.js   cf378997394784ba4c58aee8923217322794ea51
README.md   4cc7d024bb37efd3ec8f449ac90aded196f97914</code></pre>
</article></body></html>
%%@EDL:Verification.txt
Engineering Decision Lab 1.1 | EE703 | MATLAB Online
23 December 2026 | R2026b Update 2, build 26.2.0.3468271

Reproduce from the project root with EDL_Start_v11('test').
The unpacked project was tested by running RunTests(true) from EDL.
The test folder is temporary and removed automatically.

Native execution log, selected lines
PASS: callbacks for 15 models, 55 studies, 194 chart selections, 2 native PNG exports.
PASS: app execution and nonblank chart images verified.
PASS: MATLAB components, callbacks and native chart export.
PASS: all selected tests completed in 83.60 seconds.

Coverage
- Numerical model validation, input and expression checks, clocks and event order,
  independent analytical references, optimization constraints and repeatability.
- All seven tabs, evaluation, optimization, traces, scenarios, sensitivity,
  noise, parameter editing, invalid values, and model save and reload.
- An exported sweep and deterministic study. Both PNG files contained colored
  pixels. The suite checked the corresponding sweep and sample CSV files.
- The ECG sensitivity study produced three CSV files, two FIG files, two PNG
  files and a PDF. Both PNG files were checked for nonuniform image data.

The chart updates when the user changes the metric or chart type.
MATLAB Online displays a static chart. Desktop MATLAB uses native axes.
The sensitivity study exports editable FIG files and a two-page PDF.
The automatic checks do not operate every native file chooser, inspect each
pixel visually, or establish compatibility with every MATLAB release.

ECG analytic checks
At three devices, mean operating time 8 h and mean repair time 2 h, two
technicians yield 81.079664% over the initial 24 h and 79.681275% in steady
state. The 80% mean target requires two and three technicians respectively.
With two technicians the stationary repair limit is 1.9619507978 h.
The availability target is a mean, not a daily probability guarantee.
The cost-only model optimizes a different objective.

The 50,000-day experiment is an independent educational model check.
These results describe simulated systems and do not establish field
performance, reliability or a staffing recommendation for a hospital.
%%@EDL:models/01_ECG.json
{
  "title": "توافر أجهزة تخطيط القلب",
  "description": "كل الأجهزة تبدأ سليمة. الزمن بالساعة. نبحث عن أقل عدد من الفنيين يحقق التوافر المطلوب.",
  "variables": {
    "k": [
      1,
      3,
      "int"
    ]
  },
  "constants": {
    "D": 3,
    "life": 8,
    "repair": 2
  },
  "random": {},
  "states": {
    "down": [
      0,
      3
    ]
  },
  "events": [
    {
      "name": "Failure",
      "clock": "rate",
      "value": "(D-down)/life",
      "set": {
        "down": "down+1"
      }
    },
    {
      "name": "Repair",
      "clock": "rate",
      "value": "min(k,down)/repair",
      "set": {
        "down": "down-1"
      }
    }
  ],
  "matrix": [],
  "initial": 0,
  "steps": 24,
  "duration": 24,
  "warmup": 0,
  "runs": 2000,
  "confidence": 0.95,
  "precision": 0.005,
  "seed": 703,
  "metrics": {
    "availability": "1-down/D",
    "queue": "max(0,down-k)"
  },
  "objective": "k",
  "constraints": [],
  "sense": "min",
  "objective2": "availability",
  "label1": "عدد الفنيين",
  "label2": "التوافر",
  "sense2": "max",
  "threshold": 0.8,
  "domain": "هندسة الأجهزة الطبية والصيانة",
  "assumptions": "أجهزة متطابقة بأعمار تشغيل أسية مستقلة. أزمنة الإصلاح أسية مستقلة. لكل فني جهاز واحد في اللحظة نفسها. الأجهزة المعطلة تنتظر إذا انشغل الفنيون. المدخلات تعليمية.",
  "units": "الزمن بالساعة. معدلات الأحداث لكل ساعة. التوافر نسبة بين صفر وواحد. الطابور عدد الأجهزة المنتظرة.",
  "laws": "عند تعطل i من الأجهزة يبلغ معدل العطل (D-i)/life ومعدل إتمام الإصلاح min(i,k)/repair. التوافر متوسط زمني للكسر 1-i/D.",
  "validation": "مع فنيين يبلغ المتوسط التحليلي لأول 24 ساعة 0.81079664 ويبلغ في الاستقرار 0.79681275. ثلاثة فنيين يحققون 0.80 في الاستقرار. عند تغيير D حدّث الحد الأعلى للحالة down ومجال k.",
  "baseline": {
    "k": 1
  },
  "scenarios": [
    {
      "name": "فني واحد",
      "values": {
        "k": 1
      }
    },
    {
      "name": "فنيان",
      "values": {
        "k": 2
      }
    },
    {
      "name": "ثلاثة فنيين",
      "values": {
        "k": 3
      }
    }
  ]
}
%%@EDL:models/02_Solar.json
{
  "title": "هامش الطاقة الشمسية",
  "description": "تقليل عدد الألواح مع اشتراط أن يحقق متوسط الهامش الحد المطلوب بالواط.",
  "variables": {
    "panels": [
      1,
      6,
      "int"
    ]
  },
  "constants": {
    "load": 350,
    "rated": 400
  },
  "random": {
    "G": [
      "uniform",
      200,
      1000
    ]
  },
  "states": {},
  "events": [],
  "matrix": [],
  "initial": 0,
  "steps": 24,
  "duration": 24,
  "warmup": 0,
  "runs": 2000,
  "confidence": 0.95,
  "precision": 0.005,
  "seed": 703,
  "metrics": {
    "margin": "panels*rated*G/1000-load",
    "risk": "panels*rated*G/1000 < load"
  },
  "objective": "panels",
  "constraints": [],
  "sense": "min",
  "objective2": "margin",
  "label1": "عدد الألواح",
  "label2": "هامش القدرة",
  "sense2": "max",
  "threshold": 50,
  "domain": "الطاقة الشمسية",
  "assumptions": "كل تكرار يمثل قراءة إشعاع مستقلة موزعة بانتظام بين 200 و1000. تتعرض الألواح كلها للقراءة نفسها. الحمل ثابت وتستبعد خسائر التحويل والحرارة والتخزين.",
  "units": "الإشعاع بالواط لكل متر مربع. الحمل وقدرة اللوح وهامش القدرة بالواط. خطر العجز احتمال.",
  "laws": "يتناسب إنتاج اللوح خطيًا مع الإشعاع المقسوم على 1000. الهامش يساوي الإنتاج الكلي ناقص الحمل. الخطر متوسط مؤشر العجز.",
  "validation": "عند لوحين يبلغ متوسط الهامش النظري 130 واط واحتمال العجز 0.296875. قيد المتوسط وحده لا يضمن استمرار تغذية الحمل.",
  "baseline": {
    "panels": 1
  },
  "scenarios": [
    {
      "name": "لوح واحد",
      "values": {
        "panels": 1
      }
    },
    {
      "name": "لوحان",
      "values": {
        "panels": 2
      }
    },
    {
      "name": "ثلاثة ألواح",
      "values": {
        "panels": 3
      }
    },
    {
      "name": "أربعة ألواح",
      "values": {
        "panels": 4
      }
    },
    {
      "name": "خمسة ألواح",
      "values": {
        "panels": 5
      }
    }
  ]
}
%%@EDL:models/03_Router.json
{
  "title": "سعة منفذ الشبكة",
  "description": "اختيار أصغر مخزن مؤقت. معيار الجودة نسبة الوقت دون امتلاء.",
  "variables": {
    "capacity": [
      1,
      8,
      "int"
    ]
  },
  "constants": {
    "arrival": 0.75,
    "service": 1
  },
  "random": {},
  "states": {
    "q": [
      0,
      8
    ]
  },
  "events": [
    {
      "name": "Arrival",
      "clock": "rate",
      "value": "arrival*(q<capacity)",
      "set": {
        "q": "q+1"
      }
    },
    {
      "name": "Departure",
      "clock": "rate",
      "value": "service*(q>0)",
      "set": {
        "q": "q-1"
      }
    }
  ],
  "matrix": [],
  "initial": 0,
  "steps": 24,
  "duration": 24,
  "warmup": 0,
  "runs": 2000,
  "confidence": 0.95,
  "precision": 0.005,
  "seed": 703,
  "metrics": {
    "acceptance": "q<capacity",
    "queue": "q"
  },
  "objective": "capacity",
  "constraints": [
    "acceptance-0.9"
  ],
  "sense": "min",
  "domain": "شبكات الحاسب والطوابير",
  "assumptions": "وصول بواسوني وخدمة أسية بخادم واحد. تمثّل السعة العدد الكلي في النظام بما فيه العنصر قيد الخدمة. يبدأ النظام فارغًا. الوصول عند الامتلاء لا يغيّر الحالة.",
  "units": "وحدة زمن متسقة للمعدلات والمدة. السعة وعدد العناصر بوحدات صحيحة. القبول هنا كسر زمني.",
  "laws": "تزيد الحالة q بمقدار واحد عند قبول وصول، وتنقص بمقدار واحد عند إتمام خدمة. المخرج acceptance متوسط مؤشر q<capacity، والمخرج queue متوسط عدد العناصر الكلي.",
  "validation": "لحد 0.90 يلزم 4 أماكن في أول 24 وحدة زمن و5 في الاستقرار. إذا زدت أقصى سعة فعدّل الحد الأعلى للحالة q أيضًا.",
  "baseline": {
    "capacity": 2
  },
  "scenarios": [
    {
      "name": "مكانان",
      "values": {
        "capacity": 2
      }
    },
    {
      "name": "ثلاثة أماكن",
      "values": {
        "capacity": 3
      }
    },
    {
      "name": "أربعة أماكن",
      "values": {
        "capacity": 4
      }
    },
    {
      "name": "خمسة أماكن",
      "values": {
        "capacity": 5
      }
    },
    {
      "name": "ستة أماكن",
      "values": {
        "capacity": 6
      }
    }
  ]
}
%%@EDL:models/04_Markov.json
{
  "title": "انتقالات حالة جهاز",
  "description": "تقدير احتمال أن يكون الجهاز سليمًا في نهاية الخطوة المحددة ومقارنة المحاكاة بالحساب المصفوفي.",
  "variables": {},
  "constants": {},
  "random": {},
  "states": {},
  "events": [],
  "matrix": [
    [
      0.9,
      0.1
    ],
    [
      0.4,
      0.6
    ]
  ],
  "initial": 0,
  "steps": 24,
  "duration": 24,
  "warmup": 0,
  "runs": 2000,
  "confidence": 0.95,
  "precision": 0.005,
  "seed": 703,
  "metrics": {
    "uptime": "state==0"
  },
  "objective": "uptime",
  "constraints": [],
  "sense": "max",
  "domain": "اعتمادية الأنظمة",
  "assumptions": "تبدأ الحالة عند 0. الحالة 0 تشغيل والحالة 1 توقف. احتمالات الانتقال ثابتة لكل خطوة وتعتمد على الحالة الحالية فقط.",
  "units": "الأفق بعدد الخطوات. المخرج احتمال بين صفر وواحد.",
  "laws": "تحتوي الصفوف احتمالات الانتقال من الحالة الحالية إلى كل حالة تالية. نحسب توزيع الحالة بعد n خطوة بضرب التوزيع الابتدائي في P^n.",
  "validation": "احتمال التشغيل في الخطوة n يساوي 0.8+0.2*(0.5^n). عند 24 خطوة يساوي 0.8000000119 تقريبًا.",
  "baseline": {}
}
%%@EDL:models/05_Dispatch.json
{
  "title": "توزيع الحمل الكهربائي",
  "description": "توزيع الطلب على مصدرين بتكلفة تربيعية مختلفة وتقليل التكلفة الإجمالية.",
  "variables": {
    "x": [
      0,
      100,
      "real"
    ],
    "y": [
      0,
      100,
      "real"
    ]
  },
  "constants": {
    "demand": 100
  },
  "random": {},
  "states": {},
  "events": [],
  "matrix": [],
  "initial": 0,
  "steps": 24,
  "duration": 24,
  "warmup": 0,
  "runs": 2000,
  "confidence": 0.95,
  "precision": 0.005,
  "seed": 703,
  "metrics": {
    "cost": "x**2+2*y**2"
  },
  "objective": "cost",
  "constraints": [
    "x+y-demand"
  ],
  "sense": "min",
  "domain": "توزيع الأحمال الكهربائية",
  "assumptions": "مصدران مستمران بحدود من صفر إلى 100 لكل منهما. يهمل النموذج خسائر الشبكة وقيود النقل ومعدلات تغير الحمل. معاملات التكلفة افتراضية.",
  "units": "الحمل والإنتاج بوحدة قدرة واحدة. التكلفة بوحدة نقدية لكل فترة.",
  "laws": "التكلفة x²+2y² دالة محدبة تمامًا. القيد x+y-demand يتطلب تلبية الطلب أو تجاوزه. تزيد التكلفة مع الإنتاج، لذلك يتحقق تساوي العرض والطلب عند الحل.",
  "validation": "عند الطلب 100 يعطي شرط تساوي التكلفة الحدية 2x=4y. الحل x=200/3 وy=100/3 والتكلفة 20000/3.",
  "baseline": {
    "x": 50,
    "y": 50
  },
  "scenarios": [
    {
      "name": "تقسيم متساوٍ",
      "values": {
        "x": 50,
        "y": 50
      }
    },
    {
      "name": "أولوية المصدر الأول",
      "values": {
        "x": 70,
        "y": 30
      }
    },
    {
      "name": "الحل التحليلي",
      "values": {
        "x": 66.66666666666667,
        "y": 33.333333333333336
      }
    },
    {
      "name": "المصدر الأول وحده",
      "values": {
        "x": 100,
        "y": 0
      }
    }
  ]
}
%%@EDL:models/06_Weibull.json
{
  "title": "جدولة الصيانة بساعات غير أسية",
  "description": "قياس توافر جهاز تتجدد دورة تشغيله بعد إصلاح ثابت المدة.",
  "variables": {},
  "constants": {},
  "random": {},
  "states": {
    "busy": [
      0,
      1
    ]
  },
  "events": [
    {
      "name": "Fail",
      "clock": "weibull",
      "value": "8",
      "shape": 1.5,
      "enabled": "1-busy",
      "set": {
        "busy": "1"
      }
    },
    {
      "name": "Restore",
      "clock": "fixed",
      "value": "2",
      "shape": 1,
      "enabled": "busy",
      "set": {
        "busy": "0"
      }
    }
  ],
  "matrix": [],
  "initial": 0,
  "steps": 24,
  "duration": 24,
  "warmup": 0,
  "runs": 2000,
  "confidence": 0.95,
  "precision": 0.005,
  "seed": 703,
  "metrics": {
    "availability": "1-busy"
  },
  "objective": "availability",
  "constraints": [],
  "sense": "max",
  "domain": "صيانة جهاز بزمن عطل غير أسي",
  "assumptions": "الجهاز يعمل من عمر صفر في البداية وبعد كل إصلاح. عمر التشغيل يتبع توزيع ويبل بمعامل شكل 1.5 ومقياس 8. الإصلاح يستغرق ساعتين بالضبط.",
  "units": "أزمنة التشغيل والإصلاح بالساعة. معامل الشكل بلا وحدة. التوافر كسر زمني.",
  "laws": "عند busy=0 تعمل ساعة العطل فقط، وعند busy=1 تعمل ساعة الاستعادة فقط. يساوي التوافر متوسط 1-busy خلال نافذة القياس.",
  "validation": "متوسط عمر التشغيل 8*Gamma(1+1/1.5) ساعة. نسبة هذا المتوسط إلى مجموع متوسطي التشغيل والإصلاح هي توافر المدى الطويل، وقد تختلف عن أول 24 ساعة.",
  "baseline": {}
}
%%@EDL:models/07_iPhone16.json
{
  "title": "مقارنة الشحن السلكي · iPhone 16 Pro",
  "description": "اختر أقل زمن مقدّر للانتقال بين مستويي شحن داخل المجال من 20٪ إلى 80٪.",
  "variables": {
    "profile": [
      1,
      2,
      "int"
    ]
  },
  "constants": {
    "soc_start": 0.2,
    "soc_target": 0.8
  },
  "random": {},
  "states": {},
  "events": [],
  "matrix": [],
  "initial": 0,
  "steps": 24,
  "duration": 24,
  "warmup": 0,
  "runs": 2000,
  "confidence": 0.95,
  "precision": 0.005,
  "seed": 703,
  "metrics": {
    "charge_min": "((min(soc_target,0.5)-min(soc_start,0.5))*(18*(profile==1)+18*(profile==2))+(max(soc_target,0.5)-max(soc_start,0.5))*(30*(profile==1)+32*(profile==2)))/0.3",
    "adapter_w": "(35*(profile==1)+40*(profile==2))",
    "initial_v": "(15*(profile==1)+15*(profile==2))"
  },
  "objective": "charge_min",
  "constraints": [
    "soc_start>=0.2",
    "soc_target<=0.8",
    "soc_target-soc_start>=0.001"
  ],
  "sense": "min",
  "label1": "زمن الشحن بالدقائق",
  "source": "https://github.com/DrHMAlanazi/ee703-output/blob/main/charging.js",
  "sourceLinks": [
    "https://www.chargerlab.com/charging-review-of-iphone-16-pro/",
    "https://www.chongdiantou.com/archives/1772622687394.html",
    "https://www.chargerlab.com/comparative-test-of-iphone-16-pro-with-apple-chargers-at-different-power/"
  ],
  "profileData": [
    [
      35,
      15,
      9,
      27,
      57
    ],
    [
      40,
      15,
      9,
      27,
      59
    ]
  ],
  "profileColumns": [
    "W",
    "V",
    "t20_min",
    "t50_min",
    "t80_min"
  ],
  "domain": "نمذجة تجريبية لأجهزة إلكترونية",
  "assumptions": "المقارنة بين شواحن الهاتف نفسه داخل دورة شحن متصلة. قد يختلف وقت جلسة تبدأ عند 20٪. قُرئ وقت بلوغ ٢٠٪ لشاحن ٣٥ واط من الرسم تقريبًا. أوقات شاحن ٤٠ واط منشورة نصًّا. أُجري الاختباران في عامين مختلفين، وأظهرت مقارنة منفصلة تقارب منحنيات ١٨ إلى ١٤٠ واط.",
  "units": "نسبة الشحن كسر عشري من 0.20 إلى 0.80، الزمن بالدقائق، القدرة الاسمية بالواط والجهد الابتدائي بالفولت.",
  "laws": "نحسب زمن كل جزء بالتناسب الخطي داخل النطاقين 20–50٪ و50–80٪ ثم نجمع الزمنين. رقم البديل يحدد ملف الشاحن كاملًا.",
  "validation": "زمن البديل الأول من 20٪ إلى 80٪ يساوي 57 − 9 = 48 دقيقة. زمن الشحن متقارب. لا يصح الجزم بتفوّق شاحن ٣٥ واط من فرق دقيقتين بين اختبارين منفصلين. بيانات من المستودع تتطلب قياسًا مستقلًا للتعميم.",
  "baseline": {
    "profile": 1
  },
  "scenarios": [
    {
      "name": "35 W · 15 V",
      "values": {
        "profile": 1
      }
    },
    {
      "name": "40 W · 15 V",
      "values": {
        "profile": 2
      }
    }
  ]
}
%%@EDL:models/08_iPhone17.json
{
  "title": "مقارنة الشحن السلكي · iPhone 17 Pro Max",
  "description": "اختر أقل زمن مقدّر للانتقال بين مستويي شحن داخل المجال من 20٪ إلى 80٪.",
  "variables": {
    "profile": [
      1,
      4,
      "int"
    ]
  },
  "constants": {
    "soc_start": 0.2,
    "soc_target": 0.8
  },
  "random": {},
  "states": {},
  "events": [],
  "matrix": [],
  "initial": 0,
  "steps": 24,
  "duration": 24,
  "warmup": 0,
  "runs": 2000,
  "confidence": 0.95,
  "precision": 0.005,
  "seed": 703,
  "metrics": {
    "charge_min": "((min(soc_target,0.5)-min(soc_start,0.5))*(22.8*(profile==1)+12*(profile==2)+12*(profile==3)+12*(profile==4))+(max(soc_target,0.5)-max(soc_start,0.5))*(28*(profile==1)+21*(profile==2)+21*(profile==3)+22*(profile==4)))/0.3",
    "adapter_w": "(20*(profile==1)+40*(profile==2)+70*(profile==3)+140*(profile==4))",
    "initial_v": "(9*(profile==1)+15*(profile==2)+15*(profile==3)+15*(profile==4))"
  },
  "objective": "charge_min",
  "constraints": [
    "soc_start>=0.2",
    "soc_target<=0.8",
    "soc_target-soc_start>=0.001"
  ],
  "sense": "min",
  "label1": "زمن الشحن بالدقائق",
  "source": "https://github.com/DrHMAlanazi/ee703-output/blob/main/charging.js",
  "sourceLinks": [
    "https://www.chargerlab.com/charging-review-of-iphone-17-pro-max/"
  ],
  "profileData": [
    [
      20,
      9,
      15.2,
      38,
      66
    ],
    [
      40,
      15,
      8,
      20,
      41
    ],
    [
      70,
      15,
      8,
      20,
      41
    ],
    [
      140,
      15,
      8,
      20,
      42
    ]
  ],
  "profileColumns": [
    "W",
    "V",
    "t20_min",
    "t50_min",
    "t80_min"
  ],
  "domain": "نمذجة تجريبية لأجهزة إلكترونية",
  "assumptions": "المقارنة بين شواحن الهاتف نفسه داخل دورة شحن متصلة. قد يختلف وقت جلسة تبدأ عند 20٪. نُشر وقتا بلوغ ٥٠٪ و٨٠٪. قدّرنا وقت بلوغ ٢٠٪ بضرب وقت بلوغ ٥٠٪ في ٠٫٤، بافتراض معدل ثابت في أول نصف من الشحن. الفروق الصغيرة غير حاسمة.",
  "units": "نسبة الشحن كسر عشري من 0.20 إلى 0.80، الزمن بالدقائق، القدرة الاسمية بالواط والجهد الابتدائي بالفولت.",
  "laws": "نحسب زمن كل جزء بالتناسب الخطي داخل النطاقين 20–50٪ و50–80٪ ثم نجمع الزمنين. رقم البديل يحدد ملف الشاحن كاملًا.",
  "validation": "زمن البديل الأول من 20٪ إلى 80٪ يساوي 66 − 15.2 = 50.8 دقيقة. يتقارب زمن الشحن مع شواحن ٤٠ و٧٠ و١٤٠ واط. يتعادل شاحنا ٤٠ و٧٠ واط في الزمن المحسوب من ٢٠٪ إلى ٨٠٪. بيانات من المستودع تتطلب قياسًا مستقلًا للتعميم.",
  "baseline": {
    "profile": 1
  },
  "scenarios": [
    {
      "name": "20 W · 9 V",
      "values": {
        "profile": 1
      }
    },
    {
      "name": "40 W Dynamic · 15 V",
      "values": {
        "profile": 2
      }
    },
    {
      "name": "70 W · 15 V",
      "values": {
        "profile": 3
      }
    },
    {
      "name": "140 W · 15 V",
      "values": {
        "profile": 4
      }
    }
  ]
}
%%@EDL:models/09_iPhone18.json
{
  "title": "مقارنة الشحن السلكي · iPhone 18 Pro Max",
  "description": "اختر أقل زمن مقدّر للانتقال بين مستويي شحن داخل المجال من 20٪ إلى 80٪.",
  "variables": {
    "profile": [
      1,
      3,
      "int"
    ]
  },
  "constants": {
    "soc_start": 0.2,
    "soc_target": 0.8
  },
  "random": {},
  "states": {},
  "events": [],
  "matrix": [],
  "initial": 0,
  "steps": 24,
  "duration": 24,
  "warmup": 0,
  "runs": 2000,
  "confidence": 0.95,
  "precision": 0.005,
  "seed": 703,
  "metrics": {
    "charge_min": "((min(soc_target,0.5)-min(soc_start,0.5))*(25*(profile==1)+10*(profile==2)+10*(profile==3))+(max(soc_target,0.5)-max(soc_start,0.5))*(25*(profile==1)+14*(profile==2)+15*(profile==3)))/0.3",
    "adapter_w": "(20*(profile==1)+40*(profile==2)+140*(profile==3))",
    "initial_v": "(9*(profile==1)+18*(profile==2)+15*(profile==3))"
  },
  "objective": "charge_min",
  "constraints": [
    "soc_start>=0.2",
    "soc_target<=0.8",
    "soc_target-soc_start>=0.001"
  ],
  "sense": "min",
  "label1": "زمن الشحن بالدقائق",
  "source": "https://github.com/DrHMAlanazi/ee703-output/blob/main/charging.js",
  "sourceLinks": [
    "https://www.chargerlab.com/charging-review-of-iphone-18-pro-max/",
    "https://www.apple.com/iphone-18-pro/specs/"
  ],
  "profileData": [
    [
      20,
      9,
      16,
      41,
      66
    ],
    [
      40,
      18,
      5,
      15,
      29
    ],
    [
      140,
      15,
      7,
      17,
      32
    ]
  ],
  "profileColumns": [
    "W",
    "V",
    "t20_min",
    "t50_min",
    "t80_min"
  ],
  "domain": "نمذجة تجريبية لأجهزة إلكترونية",
  "assumptions": "المقارنة بين شواحن الهاتف نفسه داخل دورة شحن متصلة. قد يختلف وقت جلسة تبدأ عند 20٪. نُقلت أوقات الوصول إلى ٢٠٪ و٥٠٪ و٨٠٪ من منحنى كل شاحن على حدة. في ملخّص المصدر أرقام متباينة للشحن الكامل فاستُبعدت. الجهاز المختبر نسخة السوق الصينية.",
  "units": "نسبة الشحن كسر عشري من 0.20 إلى 0.80، الزمن بالدقائق، القدرة الاسمية بالواط والجهد الابتدائي بالفولت.",
  "laws": "نحسب زمن كل جزء بالتناسب الخطي داخل النطاقين 20–50٪ و50–80٪ ثم نجمع الزمنين. رقم البديل يحدد ملف الشاحن كاملًا.",
  "validation": "زمن البديل الأول من 20٪ إلى 80٪ يساوي 66 − 16 = 50 دقيقة. سجّل شاحن آبل الديناميكي أقصر زمن. يدعم قدرة قصوى ٦٠ واط وجهدًا متغيّرًا. الفارق عن شاحن ١٤٠ واط دقيقة واحدة فقط. بيانات من المستودع تتطلب قياسًا مستقلًا للتعميم.",
  "baseline": {
    "profile": 1
  },
  "scenarios": [
    {
      "name": "20 W · 9 V",
      "values": {
        "profile": 1
      }
    },
    {
      "name": "40 W Dynamic · 18 V",
      "values": {
        "profile": 2
      }
    },
    {
      "name": "140 W · 15 V",
      "values": {
        "profile": 3
      }
    }
  ]
}
%%@EDL:models/10_Linear.json
{
  "title": "تخطيط مزيج إنتاج خطي",
  "description": "كمية منتجين تفي بالطلب الإجمالي ضمن ساعات آلة محدودة وبأقل تكلفة.",
  "variables": {
    "x": [
      0,
      12,
      "real"
    ],
    "y": [
      0,
      12,
      "real"
    ]
  },
  "constants": {
    "demand": 10,
    "hours": 16,
    "costX": 3,
    "costY": 5
  },
  "random": {},
  "states": {},
  "events": [],
  "matrix": [],
  "initial": 0,
  "steps": 24,
  "duration": 24,
  "warmup": 0,
  "runs": 2000,
  "confidence": 0.95,
  "precision": 0.005,
  "seed": 703,
  "metrics": {
    "cost": "costX*x+costY*y",
    "freeHours": "hours-2*x-y"
  },
  "objective": "cost",
  "constraints": [
    "x+y>=demand",
    "2*x+y<=hours"
  ],
  "sense": "min",
  "domain": "بحوث العمليات والإنتاج",
  "assumptions": "يمكن تجزئة الكميتين. تتطلب وحدة المنتج الأول ساعتين، ووحدة الثاني ساعة واحدة. لا توجد تكاليف ثابتة.",
  "units": "الكميات بوحدة إنتاج قابلة للتجزئة. السعة بالساعة. التكلفة بوحدة نقدية.",
  "laws": "نقلّل التكلفة الخطية مع حد أدنى للإنتاج وحد أقصى لزمن الآلة. تتحدد المنطقة الممكنة بتقاطع أنصاف المستويات وحدود المتغيرين.",
  "validation": "كل حل ممكن يحقق 3x+5y=7(x+y)−2(2x+y)≥70−32=38. تحقق النقطة x=6 وy=4 هذه التكلفة، ما يثبت أمثليتها.",
  "baseline": {
    "x": 0,
    "y": 10
  },
  "scenarios": [
    {
      "name": "المنتج الثاني",
      "values": {
        "x": 0,
        "y": 10
      }
    },
    {
      "name": "مزيج متساوٍ",
      "values": {
        "x": 5,
        "y": 5
      }
    },
    {
      "name": "استنفاد السعة",
      "values": {
        "x": 6,
        "y": 4
      }
    }
  ]
}
%%@EDL:models/11_Mixed.json
{
  "title": "توسعة سعة الحوسبة",
  "description": "تحديد عدد الوحدات المحلية الكاملة وكمية الحوسبة السحابية المرنة لتغطية طلب ثابت بأقل تكلفة.",
  "variables": {
    "modules": [
      0,
      4,
      "int"
    ],
    "rental": [
      0,
      45,
      "real"
    ]
  },
  "constants": {
    "demand": 40,
    "unitSize": 12,
    "unitCost": 28,
    "cloudCost": 4
  },
  "random": {},
  "states": {},
  "events": [],
  "matrix": [],
  "initial": 0,
  "steps": 24,
  "duration": 24,
  "warmup": 0,
  "runs": 2000,
  "confidence": 0.95,
  "precision": 0.005,
  "seed": 703,
  "metrics": {
    "cost": "unitCost*modules+cloudCost*rental",
    "surplus": "unitSize*modules+rental-demand"
  },
  "objective": "cost",
  "constraints": [
    "unitSize*modules+rental>=demand"
  ],
  "sense": "min",
  "domain": "هندسة الحاسب وتخطيط الموارد",
  "assumptions": "يُشترى كل خادم كوحدة كاملة، ويمكن استئجار كسر من سعة سحابية. الأداء متكافئ بعد التحويل لوحدة مرجعية. لا تُحتسب تكاليف الشبكة أو زمن الانتظار.",
  "units": "الخوادم أعداد صحيحة. السعة بوحدة حوسبة معيارية. التكلفة للفترة بوحدة نقدية.",
  "laws": "نقلّل مجموع التكلفة المحلية والسحابية مع اشتراط ألا تقل السعة الكلية عن الطلب. نوع المتغيرين مختلف والهدف والقيود خطية.",
  "validation": "عند تثبيت عدد الخوادم من 0 إلى 4 يكون الحد الأدنى للاستئجار max(0,40−12*modules)، والتكاليف 160 و140 و120 و100 و112. الأمثل ثلاثة خوادم وأربع وحدات سحابية.",
  "baseline": {
    "modules": 0,
    "rental": 40
  },
  "scenarios": [
    {
      "name": "السحابة وحدها",
      "values": {
        "modules": 0,
        "rental": 40
      }
    },
    {
      "name": "خادمان",
      "values": {
        "modules": 2,
        "rental": 16
      }
    },
    {
      "name": "ثلاثة خوادم",
      "values": {
        "modules": 3,
        "rental": 4
      }
    },
    {
      "name": "محلي فقط",
      "values": {
        "modules": 4,
        "rental": 0
      }
    }
  ]
}
%%@EDL:models/12_Inventory.json
{
  "title": "مخزون فترة واحدة بطلب عشوائي",
  "description": "اختيار كمية مخزون صحيحة قبل معرفة الطلب لتقليل تكلفة الفائض والعجز المتوقعة.",
  "variables": {
    "stock": [
      80,
      120,
      "int"
    ]
  },
  "constants": {
    "overage": 1,
    "shortage": 3
  },
  "random": {
    "demand": [
      "uniform",
      80,
      120
    ]
  },
  "states": {},
  "events": [],
  "matrix": [],
  "initial": 0,
  "steps": 24,
  "duration": 24,
  "warmup": 0,
  "runs": 2000,
  "confidence": 0.95,
  "precision": 0.5,
  "seed": 703,
  "metrics": {
    "loss": "overage*max(0,stock-demand)+shortage*max(0,demand-stock)",
    "risk": "demand>stock"
  },
  "objective": "loss",
  "constraints": [],
  "sense": "min",
  "domain": "سلاسل الإمداد والأمثلية بالمحاكاة",
  "assumptions": "طلب مستمر منتظم بين 80 و120، وقرار المخزون قبل رصد الطلب. فترة واحدة دون ترحيل، وتكاليف الوحدات ثابتة. كل تكرار مستقل.",
  "units": "المخزون بوحدات صحيحة والطلب بوحدات قابلة للتجزئة، والخسارة بوحدة نقدية لكل فترة. الخطر احتمال.",
  "laws": "الخسارة مجموع تكلفة الكمية المتبقية وتكلفة الطلب غير الملبّى. يقدّر متوسط التكرارات الخسارة المتوقعة.",
  "validation": "عند القيم الأصلية يساوي الكسر الحرج 3/4، والمخزون الأمثل نظريًا 110 وتكلفته المتوقعة 15 وخطر العجز 0.25. قد يغيّر ضجيج العينة ترتيب البدائل المتجاورة. دقة 0.5 مناسبة لدراسة الخسارة، واضبطها إذا درست الخطر.",
  "baseline": {
    "stock": 100
  },
  "scenarios": [
    {
      "name": "مخزون 100",
      "values": {
        "stock": 100
      }
    },
    {
      "name": "مخزون 109",
      "values": {
        "stock": 109
      }
    },
    {
      "name": "مخزون 110",
      "values": {
        "stock": 110
      }
    },
    {
      "name": "مخزون 111",
      "values": {
        "stock": 111
      }
    },
    {
      "name": "مخزون 120",
      "values": {
        "stock": 120
      }
    }
  ]
}
%%@EDL:models/13_GSMP.json
{
  "title": "توافر مكوّنين بساعات متنافسة",
  "description": "مقارنة توافر نظامين يعتمد أحدهما على عمل المكوّنين معًا ويكفي الآخر عمل واحد منهما.",
  "variables": {},
  "constants": {
    "lifeA": 5,
    "repairA": 2,
    "scaleB": 8,
    "repairB": 1.5
  },
  "random": {},
  "states": {
    "a": [
      1,
      1
    ],
    "b": [
      1,
      1
    ]
  },
  "events": [
    {
      "name": "FailA",
      "clock": "fixed",
      "value": "lifeA",
      "shape": 1,
      "enabled": "a",
      "set": {
        "a": "0"
      }
    },
    {
      "name": "RestoreA",
      "clock": "fixed",
      "value": "repairA",
      "shape": 1,
      "enabled": "1-a",
      "set": {
        "a": "1"
      }
    },
    {
      "name": "FailB",
      "clock": "weibull",
      "value": "scaleB",
      "shape": 1.5,
      "enabled": "b",
      "set": {
        "b": "0"
      }
    },
    {
      "name": "RestoreB",
      "clock": "fixed",
      "value": "repairB",
      "shape": 1,
      "enabled": "1-b",
      "set": {
        "b": "1"
      }
    }
  ],
  "matrix": [],
  "initial": 0,
  "steps": 24,
  "duration": 21,
  "warmup": 0,
  "runs": 2000,
  "confidence": 0.95,
  "precision": 0.005,
  "seed": 703,
  "metrics": {
    "upA": "a",
    "upB": "b",
    "series": "a*b",
    "parallel": "max(a,b)"
  },
  "objective": "parallel",
  "constraints": [],
  "sense": "max",
  "domain": "اعتمادية الأنظمة متعددة المكوّنات",
  "assumptions": "الحالة 1 تشغيل و0 توقف. المكوّنان يعملان في البداية ويخضعان لإصلاح مستقل مع تجديد العمر. لا تتوقف ساعة مكوّن بسبب حدث يخص الآخر.",
  "units": "كل الأزمنة بالساعة. مقياس ويبل بالساعة ومعامل شكله 1.5. جميع المخرجات كسور زمنية.",
  "laws": "فضاء الحالة {0,1}². لكل مكوّن ساعة نشطة واحدة. عند انتهاء أقرب ساعة تتغير حالته وحدها، وتبقى للساعة الأخرى مدتها المتبقية. تشغيل التوالي يتطلب الاثنين وتشغيل التوازي يتطلب واحدًا على الأقل.",
  "validation": "يتوقف المكوّن الأول عند الساعات 5 و12 و19 ويعود عند 7 و14 و21. متوسط تشغيله على 21 ساعة يساوي 15/21 لكل مسار. تحقق أيضًا من العلاقة series+parallel=upA+upB.",
  "baseline": {}
}
%%@EDL:models/14_Template.json
{
  "title": "قالب قابل للتعديل",
  "description": "مثال مصغّر قابل للتشغيل. انسخ الملف باسم جديد وحدد حدود نظامك ومدخلاته وقوانينه وهدفه ووسيلة التحقق.",
  "variables": {
    "x": [
      0,
      10,
      "int"
    ]
  },
  "constants": {
    "target": 5
  },
  "random": {},
  "states": {},
  "events": [],
  "matrix": [],
  "initial": 0,
  "steps": 24,
  "duration": 24,
  "warmup": 0,
  "runs": 2000,
  "confidence": 0.95,
  "precision": 0.005,
  "seed": 703,
  "metrics": {
    "loss": "(x-target)**2"
  },
  "objective": "loss",
  "constraints": [],
  "sense": "min",
  "domain": "قالب عام",
  "assumptions": "قرار صحيح واحد وهدف معلوم. استبدل هذه العبارة بافتراضات مسألتك.",
  "units": "القرار والهدف بوحدة متجانسة والخسارة بمربعها.",
  "laws": "نقلّل مربع انحراف القرار عن الهدف.",
  "validation": "في القالب الافتراضي تكون الخسارة صفرًا عند x=5. حدّث معيار التحقق مع كل تغيير في المسألة.",
  "baseline": {
    "x": 4
  },
  "scenarios": [
    {
      "name": "قيمة البداية",
      "values": {
        "x": 4
      }
    },
    {
      "name": "الهدف",
      "values": {
        "x": 5
      }
    },
    {
      "name": "البديل",
      "values": {
        "x": 6
      }
    }
  ]
}
%%@EDL:models/15_ECGCost.json
{
  "title": "تكلفة الصيانة في الاستقرار · الأسبوع 11",
  "description": "ما أقل تكلفة متوقعة للساعة مع احتساب تكلفة الفني والأجهزة المعطلة؟",
  "variables": {
    "k": [
      1,
      3,
      "int"
    ]
  },
  "constants": {
    "D": 3,
    "life": 8,
    "repair": 2,
    "wage": 35,
    "penalty": 180
  },
  "random": {},
  "states": {
    "down": [
      0,
      3
    ]
  },
  "events": [
    {
      "name": "Failure",
      "clock": "rate",
      "value": "(D-down)/life",
      "set": {
        "down": "down+1"
      }
    },
    {
      "name": "Repair",
      "clock": "rate",
      "value": "min(k,down)/repair",
      "set": {
        "down": "down-1"
      }
    }
  ],
  "matrix": [],
  "initial": 0,
  "steps": 24,
  "duration": 24,
  "warmup": 0,
  "runs": 2000,
  "confidence": 0.95,
  "precision": 0.005,
  "seed": 70311,
  "metrics": {
    "cost": "wage*k+penalty*down",
    "unavailable": "down",
    "availability": "1-down/D"
  },
  "objective": "cost",
  "constraints": [],
  "sense": "min",
  "label1": "تكلفة الساعة",
  "horizon": "steady",
  "baseline": {
    "k": 1
  },
  "assumptions": "تكاليف تعليمية. يُدفع الأجر حتى في فترات الخمول. لا يوجد قيد توافر إضافي.",
  "units": "الزمن بالساعة والتكلفة بالريال لكل ساعة.",
  "laws": "التكلفة المتوقعة تساوي أجر الطاقم مضافًا إليه غرامة التعطل مضروبة في متوسط عدد الأجهزة المتوقفة.",
  "validation": "الفني الواحد يحقق 179.507 ريال لكل ساعة تقريبًا. استخدم ECG_Week11 لمقارنة العينات المقترنة من توزيع الاستقرار مباشرة. المحاكاة الزمنية العامة تبدأ بأجهزة سليمة وتصف اليوم الأول فقط.",
  "domain": "صيانة التجهيزات الطبية"
}
%%@EDL:DONE
%}
