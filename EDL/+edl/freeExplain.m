function [answer,model]=freeExplain(prompt,transport)
%% One user-initiated request. Tests inject a transport without access to credentials.
assert(ischar(prompt)&&isrow(prompt)&&~isempty(strtrim(prompt))&&numel(prompt)<=6000,...
    'EDL:Prompt','ملخص النتيجة فارغ أو طويل جدًا.');
if nargin<2,transport=@request;end
endpoint='https://openrouter.ai/api/v1/chat/completions';
body.model='openrouter/free';
body.provider.max_price=struct('prompt',0,'completion',0,'request',0);
body.messages={struct('role','user','content',prompt)};
body.stream=false;
body.max_tokens=1600;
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
switch status
    case 200
        %% Validate the answer before displaying any provider content.
    case {401,403}
        error('EDL:Denied','رفضت الخدمة الطلب. راجع المفتاح وصلاحياته وإعدادات الخصوصية.');
    case 429
        error('EDL:Limit','بلغت حد الطلبات المجانية. جرّب لاحقًا أو اقرأ الشرح المحلي.');
    case {402,404,503}
        error('EDL:FreeOnly','لا يتوفر مسار مجاني للطلب حاليًا. لم يُطلب نموذج مدفوع.');
    otherwise
        error('EDL:Provider','لم تكتمل الاستجابة. يبقى الشرح المحلي متاحًا.');
end
try
    if isfield(data,'usage')&&isstruct(data.usage)&&isfield(data.usage,'cost')
        cost=data.usage.cost;
        if ~isempty(cost)&&~(isnumeric(cost)&&isscalar(cost)&&cost==0)
            error('EDL:Cost','Unexpected reported cost.');
        end
    end
    c=data.choices;
    if iscell(c),c=c{1};else,c=c(1);end
    if isfield(c,'finish_reason')&&~strcmp(c.finish_reason,'stop')
        error('EDL:Incomplete','Incomplete response.');
    end
    raw=c.message.content;
    if isstring(raw)&&isscalar(raw),raw=char(raw);end
    assert(ischar(raw)&&isrow(raw)&&~isempty(strtrim(raw))&&numel(raw)<=16000);
    answer=strtrim(raw);
    model=body.model;
    if isfield(data,'model')&&ischar(data.model)&&isrow(data.model)&&...
            ~isempty(regexp(data.model,'^[a-zA-Z0-9_./:+-]{1,150}$','once'))
        model=data.model;
    end
    assert(isempty(regexpi([answer ' ' model],'sk-or-|Bearer\s','once')));
catch issue
    if strcmp(issue.identifier,'EDL:Cost')
        error('EDL:Cost','أبلغ المزوّد عن تكلفة غير متوقعة. راجع سجل الاستخدام قبل تكرار الطلب.');
    end
    error('EDL:Reply','وصل رد فارغ أو غير مكتمل. راجع الشرح المحلي أو أعد المحاولة.');
end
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
if code==200
    data=reply.Body.Data;
    if isa(data,'uint8'),data=native2unicode(data(:)','UTF-8');end
    if ischar(data)||isstring(data),data=jsondecode(data);end
end
end
