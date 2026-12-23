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
[answer,model]=edl.freeExplain(prompt,@fixture);
assert(strcmp(answer,'تفسير تجريبي')&&strcmp(model,'sample/model:free'));
codes=[401 402 403 404 429 500 503 0 -1 -2 -3 -4 -5 -6 -7];
expected={'Denied','FreeOnly','Denied','FreeOnly','Limit','Provider','FreeOnly',...
    'Network','Reply','Reply','Reply','Cost','Limit','Reply','Key'};
for j=1:numel(codes)
    code=codes(j);
    failed=false;
    try
        edl.freeExplain(prompt,@badFixture);
    catch ex
        failed=strcmp(ex.identifier,['EDL:' expected{j}])&&~contains(ex.message,'PRIVATE_MARKER');
    end
    assert(failed,'An invalid provider response was accepted.');
end
fprintf('PASS: offline interpretations, private text exclusion, free-only routing and simulated responses.\n');
    function [status,reply]=fixture(url,body)
        assert(strcmp(url,'https://openrouter.ai/api/v1/chat/completions'));
        assert(strcmp(body.model,'openrouter/free')&&~isfield(body,'models'));
        assert(isequal(body.provider.max_price,struct('prompt',0,'completion',0,'request',0)));
        assert(numel(body.messages)==1&&strcmp(body.messages{1}.content,prompt));
        assert(~contains(jsonencode(body),'PRIVATE_MARKER'));
        status=200;reply.model='sample/model:free';reply.usage.cost=0;
        reply.choices.message.content='تفسير تجريبي';reply.choices.finish_reason='stop';
    end
    function [status,reply]=badFixture(url,body)
        [status,reply]=fixture(url,body);
        switch code
            case 0,error('PRIVATE_MARKER');
            case -1,reply.choices=[];
            case -2,reply.choices.message.content=' ';
            case -3,reply.choices.finish_reason='length';
            case -4,reply.usage.cost=1;
            case -5,reply.error.code=429;
            case -6,reply.choices.message.content='Bearer PRIVATE_MARKER';
            case -7,error('EDL:Key','PRIVATE_MARKER');
            otherwise,status=code;reply=struct('error','PRIVATE_MARKER');
        end
    end
end
