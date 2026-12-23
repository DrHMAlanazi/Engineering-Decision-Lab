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
