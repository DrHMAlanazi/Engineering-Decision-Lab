function r=simRules(m)
%% Compile the transition expressions once, before any clock is advanced.
s=fieldnames(m.states); r=m.events;
if isempty(r) || ~isstruct(r) || isempty(s) || numel(r)>100 || numel(s)>100
    error('EDL:Events','Use 1 to 100 states and 1 to 100 event definitions.');
end
if numel(unique({r.name}))~=numel(r)
    error('EDL:Events','Event names must be distinct.');
end
validateattributes(m.duration,{'numeric'},{'scalar','real','finite','positive'});
validateattributes(m.warmup,{'numeric'},{'scalar','real','finite','nonnegative'});
if ~isfinite(m.duration+m.warmup) || m.duration+m.warmup<=m.warmup
    error('EDL:Time','Measurement window is too small or too large for this clock.');
end
for i=1:numel(s)
    v=m.states.(s{i});
    validateattributes(v,{'numeric'},{'numel',2,'real','finite','nonnegative'});
    if v(1)>v(2)
        error('EDL:State','State %s starts outside its bounds.',s{i});
    end
end
for j=1:numel(r)
    if isempty(r(j).name) || ~any(strcmp(r(j).clock,{'rate','fixed','weibull'}))
        error('EDL:Clock','Each named event needs a rate, fixed or weibull clock.');
    end
    if strcmp(r(j).clock,'weibull')
        validateattributes(r(j).shape,{'numeric'},{'scalar','real','finite','positive'});
    end
    if ~isfield(r,'enabled') || isempty(r(j).enabled)
        r(j).enabled='1';
    end
    r(j).enabled=edl.expr(r(j).enabled);
    r(j).value=edl.expr(r(j).value);
    if ~isstruct(r(j).set) || ~isscalar(r(j).set)
        error('EDL:Update','Every event must define a set object.');
    end
    a=fieldnames(r(j).set);
    if ~all(ismember(a,s)), error('EDL:Update','An event updates an undeclared state.'); end
    for k=1:numel(a)
        r(j).set.(a{k})=edl.expr(r(j).set.(a{k}));
    end
    r(j).targets=a;
end
end
