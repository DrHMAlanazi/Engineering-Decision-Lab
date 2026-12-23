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
