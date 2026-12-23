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
