function m=model(src)
%% Load a numbered example, JSON file, JSON text or an in-memory model.
if nargin==0, src=1; end
if isnumeric(src)
    integer(src,1,flintmax);
    folder=fullfile(fileparts(fileparts(mfilename('fullpath'))),'models');
    f=dir(fullfile(folder,sprintf('%02d_*.json',src)));
    assert(numel(f)==1,'Unknown model number.');
    src=fullfile(folder,f(1).name);
end
if ischar(src)||isstring(src)
    src=strtrim(textValue(src));
    bom=native2unicode(uint8([239 187 191]),'UTF-8');
    if startsWith(src,bom),src=strtrim(src(numel(bom)+1:end));end
    if ~startsWith(src,'{')
        fid=fopen(src,'rb'); assert(fid>=0,'Model file not found.');
        c=onCleanup(@()fclose(fid));
        bytes=fread(fid,Inf,'*uint8')';
        if numel(bytes)>=3 && isequal(bytes(1:3),uint8([239 187 191])),bytes=bytes(4:end);end
        src=native2unicode(bytes,'UTF-8');
    end
    src=jsondecode(src);
end
assert(isstruct(src)&&isscalar(src),'Expected a single model object.');
if isfield(src,'model'), src=src.model; end
m=defaults(src,struct('title','Custom study','description','','domain','','assumptions','',...
    'units','','laws','','validation','','notes','','constants',struct(),'variables',struct(),...
    'states',struct(),'random',struct(),'matrix',[],'events',[],'initial',0,'steps',24,...
    'duration',24,'warmup',0,'seed',703,'runs',2000,'confidence',.95,'precision',.005,...
    'paired',false,'baseline',struct(),'objective','','sense','min','objective2','','sense2','max',...
    'threshold',[],'constraints',{{}},'references',struct(),'scenarios',[],...
    'search',struct(),'stopping',struct(),'horizon','window','chance',struct()));
assert(islogical(m.paired)&&isscalar(m.paired),'paired must be true or false.');
for field={'constants','variables','states','random','baseline','references','metrics'}
    k=field{1};
    assert(isfield(m,k)&&isstruct(m.(k))&&isscalar(m.(k)),['Expected one object under ' k '.']);
end
assert(~isempty(fieldnames(m.metrics)),...
    'Define at least one output under metrics.');
if isfield(m,'callback')
    assert(isa(m.callback,'function_handle') && isempty(m.events) && isempty(m.matrix),...
        'External model requires a trusted MATLAB function handle supplied in memory. Reattach it before running.');
end
names=fieldnames(m.metrics);
if isstring(m.objective),m.objective=textValue(m.objective);end
if isempty(m.objective),m.objective=names{1};end
if ~isempty(m.events) && isempty(fieldnames(m.states)),error('EDL:States','Define event states.');end
if isempty(m.events) && ~isempty(fieldnames(m.states)),error('EDL:States','State variables require events.');end
if isnumeric(m.objective),m.objective=num2str(scalar(m.objective),17);end
if isempty(m.objective2),m.objective2='';end
if ~isempty(m.threshold),m.threshold=scalar(m.threshold);end
for field={'title','domain','description','laws','units','assumptions','notes','validation',...
        'objective','objective2','sense','sense2','horizon'}
    m.(field{1})=textValue(m.(field{1}));
end
for field=fieldnames(m.references)'
    m.references.(field{1})=scalar(m.references.(field{1}));assert(isfield(m.metrics,field{1}),'Unknown reference metric.');
end
if isempty(m.constraints),m.constraints={};end
if ischar(m.constraints)||isstring(m.constraints),m.constraints=cellstr(m.constraints);end
assert(iscell(m.constraints)&&(isempty(m.constraints)||isvector(m.constraints)),'Expected constraint expressions.');
for j=1:numel(m.constraints),m.constraints{j}=textValue(m.constraints{j});end
%% Integer arithmetic saturates before modular seed offsets and fractional calculations.
for k={'seed','runs','initial','steps','duration','warmup','confidence','precision'}
    m.(k{1})=scalar(m.(k{1}));
end
m.search=defaults(m.search,struct('method','auto','budget',240,'runs',min(500,m.runs),'tolerance',1e-7));
m.stopping=defaults(m.stopping,struct('mode','fixed','metric',names{1},'batch',min(m.runs,500),...
    'maxRuns',max(10000,m.runs),'range',[]));
m.chance=defaults(m.chance,struct('metric','','cutoff',0,'sense','max','required',.8));
m.search.method=lower(textValue(m.search.method));
assert(any(strcmp(m.search.method,{'auto','enumerate','linear','de','hybrid'})),'Unknown search method.');
m.stopping.mode=textValue(m.stopping.mode); m.stopping.metric=textValue(m.stopping.metric);
m.chance.metric=textValue(m.chance.metric); m.chance.sense=textValue(m.chance.sense);
integer(m.seed,0,2^32-1); integer(m.runs,30,1000000); integer(m.steps,1,100000);
m.search.budget=integer(m.search.budget,1,1000000); m.search.runs=integer(m.search.runs,30,1000000);
m.search.tolerance=scalar(m.search.tolerance); assert(m.search.tolerance>=0&&m.search.tolerance<.1,'Invalid tolerance.');
assert(m.duration>0 && m.warmup>=0 && isfinite(m.duration+m.warmup) && ...
    m.duration+m.warmup>m.warmup && m.precision>0,...
    'Use positive duration and precision, nonnegative warm-up.');
assert(m.confidence>.5&&m.confidence<1-1e-10,'Check confidence level.');
assert(any(strcmp(m.sense,{'min','max'}))&&any(strcmp(m.sense2,{'min','max'})),'Use min or max.');
assert(any(strcmp(m.horizon,{'window','steady'})),'Unknown decision horizon.');
assert(isfield(m.metrics,m.stopping.metric)&&any(strcmp(m.stopping.mode,{'fixed','sequential'})),...
    'Check stopping metric and mode.');
m.stopping.batch=integer(m.stopping.batch,30,1000000);m.stopping.maxRuns=integer(m.stopping.maxRuns,30,1000000);
if strcmp(m.stopping.mode,'sequential')
    assert(m.stopping.maxRuns>=m.stopping.batch && ceil(m.stopping.maxRuns/m.stopping.batch)<=1000,...
        'Use 1 to 1000 planned looks.');
end
b=m.stopping.range;
assert(isempty(b)||(isnumeric(b)&&isreal(b)&&isvector(b)&&numel(b)==2&&all(isfinite(b))&&b(2)>b(1)),...
    'Invalid stopping range.');
if ~isempty(b),m.stopping.range=double(b);end
if ~isempty(m.objective2)
    scalar(m.threshold);
    code=edl.expr(m.objective2);
    assert(~any(strcmp(code.tokens{end},{'<','>','<=','>=','==','!='})),'Enter second output without an outer comparison.');
end
if ~isempty(m.chance.metric)
    m.chance.cutoff=scalar(m.chance.cutoff);m.chance.required=scalar(m.chance.required);
    assert(isfield(m.metrics,m.chance.metric)&&m.chance.required>0&&m.chance.required<=1&&...
        any(strcmp(m.chance.sense,{'max','min'}))&&strcmp(m.horizon,'window'),...
        'Chance constraint needs a valid metric, direction, probability and finite window.');
end
%% Metrics see model inputs and the current state. Decisions see metric means.
inputs=[fieldnames(m.variables);fieldnames(m.constants)];
observed=[inputs;fieldnames(m.states);fieldnames(m.random)];
if ~isempty(m.matrix),observed{end+1,1}='state';end
outputs=[inputs;names];
allNames={};
for key={'variables','constants','states','random','metrics'}
    obj=m.(key{1});
    fn=fieldnames(obj);
    for j=1:numel(fn)
        k=fn{j};
        assert(isvarname(k)&&~any(strcmp(k,{'neg','pos','state','where','min','max','sqrt','exp','sin','cos','log','abs','round','floor','ceil'})),...
            'Use distinct valid MATLAB names without reserved functions or state.');
        v=obj.(k);
        switch key{1}
            case 'variables'
                assert(iscell(v)&&isvector(v)&&numel(v)==3,'Use [lower,upper,"int" or "real"].');
                v{1}=scalar(v{1}); v{2}=scalar(v{2}); v{3}=textValue(v{3});
                assert(v{1}<=v{2}&&isfinite(v{2}-v{1})&&any(strcmp(v{3},{'int','real'})),'Decision type or bounds invalid.');
                if strcmp(v{3},'int'), integer(v{1},-flintmax,flintmax);integer(v{2},-flintmax,flintmax);end
                if ~isfield(m.baseline,k),m.baseline.(k)=v{1};end
                m.variables.(k)=v;
            case 'constants',m.constants.(k)=scalar(v);
            case 'random'
                m.random.(k)=distribution(v);
            case 'states'
                assert(isnumeric(v)&&isreal(v)&&isvector(v)&&numel(v)==2&&all(isfinite(v))&&v(1)>=0&&v(1)<=v(2),...
                    'State must be [initial, upper].');
                m.states.(k)=double(v);
            case 'metrics'
                if isfield(m,'callback'),checkExpr(v);else,checkExpr(v,observed);end
        end
    end
    allNames=[allNames;fn(:)];
end
assert(numel(unique(allNames))==numel(allNames),'Duplicate variable, constant, random input, state or output.');
assert(isempty(m.matrix)||isempty(m.events),'Choose events OR a transition matrix.');
assert(isempty(m.matrix)||isempty(fieldnames(m.random)),'Use fixed or decision-dependent transition probabilities.');
if ~isempty(m.matrix)
    m.matrix=transitionRows(m.matrix,inputs);
    integer(m.initial,0,size(m.matrix,1)-1);
end
if ~isempty(m.events)
    assert(isvector(m.events)&&numel(m.events)<=100&&numel(fieldnames(m.states))<=100,...
        'Use at most 100 events and 100 states.');
    events=struct('name',{},'clock',{},'value',{},'enabled',{},'shape',{},'set',{});
    for i=1:numel(m.events)
        if iscell(m.events),e=m.events{i};else,e=m.events(i);end
        e=defaults(e,struct('enabled','1','shape',1,'set',struct()));
        e.name=textValue(e.name); e.clock=textValue(e.clock); e.shape=scalar(e.shape);
        checkExpr(e.enabled,observed);checkExpr(e.value,observed);
        assert(~isempty(strtrim(e.name))&&any(strcmp(e.clock,{'rate','fixed','weibull'}))&&...
            (~strcmp(e.clock,'weibull')||e.shape>0),'Invalid event clock, name or shape.');
        assert(isstruct(e.set)&&isscalar(e.set),'Use a single object for an event update.');
        kk=fieldnames(e.set);
        for j=1:numel(kk),assert(isfield(m.states,kk{j}),'Unknown state in event update.');checkExpr(e.set.(kk{j}),observed);end
        events(i)=struct('name',e.name,'clock',e.clock,'value',e.value,'enabled',e.enabled,'shape',e.shape,'set',e.set);
    end
    assert(numel(unique({events.name}))==numel(events),'Event names must be distinct.');
    m.events=events;
end
checkExpr(m.objective,outputs);
g=edl.residuals(m);
for j=1:numel(g),checkExpr(g{j},outputs);end
m.baseline=edl.checkX(m,m.baseline);
end

function a=defaults(a,b)
assert(isstruct(a)&&isscalar(a),'Expected a JSON object.');
fn=fieldnames(b);
for j=1:numel(fn),if ~isfield(a,fn{j}),a.(fn{j})=b.(fn{j});end,end
end
function x=scalar(x)
assert(isnumeric(x)&&isreal(x)&&isscalar(x)&&isfinite(x),'Expected one finite numeric value.');
x=double(x);
end
function x=integer(x,l,h)
x=scalar(x);assert(fix(x)==x&&x>=l&&x<=h,'Integer value outside allowed range.');
end
function s=textValue(s)
if isstring(s)&&isscalar(s)&&~ismissing(s),s=char(s);end
assert(ischar(s)&&(isrow(s)||isempty(s)),'Expected one text value.');
end
function checkExpr(v,allowed)
if isnumeric(v),v=scalar(v);else,v=textValue(v);end
code=edl.expr(v);
if nargin==1,return;end
refs=code.tokens(code.arity==0 & isnan(code.num));
for i=1:numel(refs)
    if ~any(strcmp(refs{i},allowed))
        error('EDL:Name','Unknown symbol "%s" in %s',refs{i},code.source);
    end
end
end
function v=distribution(v)
assert(iscell(v)&&isvector(v)&&any(numel(v)==[2 3]),'Check distribution specification.');
v{1}=lower(textValue(v{1}));
if numel(v)==2 && strcmp(v{1},'exp'),v{3}=0;end
assert(numel(v)==3,'Specify both distribution parameters.');
v{2}=scalar(v{2}); v{3}=scalar(v{3});
switch v{1}
    case 'normal',valid=v{3}>0;
    case 'uniform',valid=v{2}<v{3}&&isfinite(v{3}-v{2});
    case 'weibull',valid=v{2}>0&&v{3}>0;
    case 'exp',valid=v{2}>0&&v{3}==0;
    otherwise,error('EDL:Distribution','Unknown distribution %s.',v{1});
end
assert(valid,['Invalid parameters for ' v{1} '.']);
end
function M=transitionRows(M,inputs)
%% Mixed JSON matrices can decode as a column of numeric or cell rows.
if iscell(M)&&isvector(M)&&all(cellfun(@(r)iscell(r)||(isnumeric(r)&&~isscalar(r)),M))
    n=numel(M); assert(n<=256,'At most 256 Markov states.');
    rows=cell(n,n);
    for j=1:n
        r=M{j}; assert(isvector(r)&&numel(r)==n,'Expected a square transition matrix.');
        if isnumeric(r),r=num2cell(r);end
        rows(j,:)=reshape(r,1,n);
    end
    M=rows;
end
assert(ismatrix(M)&&size(M,1)==size(M,2)&&size(M,1)<=256,'Expected a square transition matrix of at most 256 states.');
if iscell(M)
    for j=1:numel(M),checkExpr(M{j},inputs);end
else
    assert(isnumeric(M)&&isreal(M),'Use numeric probabilities or expressions.');
    M=double(M);
    assert(all(isfinite(M(:)))&&all(M(:)>=0)&&all(abs(sum(M,2)-1)<=1e-10),...
        'Transition probabilities must be nonnegative and each row must sum to one.');
end
end
