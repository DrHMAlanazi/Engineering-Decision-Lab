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
