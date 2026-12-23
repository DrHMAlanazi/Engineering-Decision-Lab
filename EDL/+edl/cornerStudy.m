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
