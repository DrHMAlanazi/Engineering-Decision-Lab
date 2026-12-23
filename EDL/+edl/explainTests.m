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
