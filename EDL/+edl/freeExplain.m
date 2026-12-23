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
