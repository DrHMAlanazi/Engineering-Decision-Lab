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
