function value=expr(s,env)
%% Compile once to postfix, then evaluate only the allowed vector operations.
persistent keys codes
if ~isstruct(s)
    %% Validate before formatting. A complex value can lose its imaginary part,
    %% and converting a numeric vector to char can change it into an expression.
    if isnumeric(s)
        if ~isscalar(s) || ~isreal(s) || ~isfinite(s)
            error('EDL:Expression','A numeric expression must be a finite real scalar.');
        end
        s=sprintf('%.17g',s);
    elseif isstring(s) && isscalar(s)
        s=char(s);
    elseif ~ischar(s) || ~isrow(s)
        error('EDL:Expression','Enter a single expression as text or a numeric scalar.');
    end
    if isempty(keys), keys={}; codes={}; end
    hit=find(strcmp(keys,s),1);
    if isempty(hit)
        code=compileText(s);
        if numel(keys)>=512, keys=keys(257:end); codes=codes(257:end); end
        keys{end+1}=s; codes{end+1}=code;
    else
        code=codes{hit};
    end
else
    code=s;
end
if nargin==1, value=code; return; end
stack=cell(1,numel(code.tokens)); j=0;
for i=1:numel(code.tokens)
    t=code.tokens{i}; ar=code.arity(i);
    if ar==0
        if ~isnan(code.num(i))
            z=code.num(i);
        else
            if ~isfield(env,t), error('EDL:Name','Unknown symbol "%s" in %s',t,code.source); end
            z=env.(t);
        end
    elseif ar==1
        a=stack{j};
        switch t
            case 'neg', z=-a;
            case 'pos', z=a;
            case 'abs', z=abs(a);
            case 'sqrt',z=sqrt(a);
            case 'exp', z=exp(a);
            case 'log', z=log(a);
            case 'sin', z=sin(a);
            case 'cos', z=cos(a);
            case 'floor',z=floor(a);
            case 'ceil',z=ceil(a);
            case 'round',z=round(a);
        end
    elseif ar==2
        a=stack{j-1}; b=stack{j};
        switch t
            case '+', z=a+b;
            case '-', z=a-b;
            case '*', z=a.*b;
            case '/', z=a./b;
            case '^', z=a.^b;
            case 'min',z=min(a,b);
            case 'max',z=max(a,b);
            case '==',z=double(a==b);
            case '!=',z=double(a~=b);
            case '>=',z=double(a>=b);
            case '<=',z=double(a<=b);
            case '<',z=double(a<b);
            case '>',z=double(a>b);
        end
    else
        choose=stack{j-2}~=0;
        z=choose.*stack{j-1}+(~choose).*stack{j};
    end
    if ~isnumeric(z) || ~isreal(z) || any(~isfinite(z(:)))
        error('EDL:Domain','Invalid real result in %s (at %s)',code.source,t);
    end
    j=j+1-ar; stack{j}=z;
end
value=stack{1};
end

function code=compileText(s)
assert(isrow(s) && numel(s)<=2000,'Expression empty or too long.');
u=regexprep(strrep(strrep(s,'**','^'),'~=','!='),'\.([*/^])','$1');
pat='(?:\d+\.?\d*|\.\d+)(?:[Ee][+-]?\d+)?|[A-Za-z][A-Za-z_0-9]*|>=|<=|==|!=|[+\-*/^(),<>]|\s+';
a=regexp(u,pat,'match');
assert(strcmp([a{:}],u),'Unsupported character in expression.');
a=a(~cellfun(@(q)isempty(strtrim(q)),a));
assert(~isempty(a) && numel(a)<=500,'Empty expression or too many tokens.');
[r,k,ar]=parsePart(a,1,1,0);
assert(k==numel(a)+1,'Unexpected symbol or chained comparison.');
num=nan(size(ar));
for i=find(ar==0)
    if ~isletter(r{i}(1))
        num(i)=str2double(r{i}); assert(isfinite(num(i)),'Invalid number.');
    end
end
code=struct('tokens',{r},'arity',ar,'num',num,'source',s);
end

function [r,k,ar]=parsePart(a,k,p,depth)
assert(depth<=80 && k<=numel(a),'Missing operand or excessive nesting.');
t=a{k}; k=k+1;
if any(strcmp(t,{'+','-'}))
    [r,k,ar]=parsePart(a,k,4,depth+1);
    if t=='-', r{end+1}='neg'; else, r{end+1}='pos'; end
    ar(end+1)=1;
elseif strcmp(t,'(')
    [r,k,ar]=parsePart(a,k,1,depth+1);
    assert(k<=numel(a) && strcmp(a{k},')'),'Missing closing parenthesis.'); k=k+1;
elseif isletter(t(1)) && k<=numel(a) && strcmp(a{k},'(')
    if any(strcmp(t,{'abs','exp','sqrt','log','cos','sin','ceil','floor','round'})), n=1;
    elseif any(strcmp(t,{'min','max'})), n=2;
    elseif strcmp(t,'where'), n=3;
    else, error('EDL:Function','Unsupported function %s',t);
    end
    r={}; ar=[];
    for b=1:n
        if b>1, assert(k<=numel(a) && strcmp(a{k},','),'Missing function argument.'); end
        [rhs,k,ra]=parsePart(a,k+1,1,depth+1);
        r=[r rhs]; ar=[ar ra];
    end
    assert(k<=numel(a) && strcmp(a{k},')'),'Check function argument count.');
    k=k+1; r{end+1}=t; ar(end+1)=n;
else
    assert(isletter(t(1))||isfinite(str2double(t)),'Expected a numeric value or name.');
    r={t}; ar=0;
end
comp=false;
while k<=numel(a)
    op=a{k};
    switch op
        case {'==','!=','>=','<=','<','>'}, q=1;
        case {'+','-'}, q=2;
        case {'*','/'}, q=3;
        case '^',q=5;
        otherwise, break
    end
    if q<p, break; end
    if q==1, assert(~comp,'Split chained comparisons.'); comp=true; end
    [right,k,ra]=parsePart(a,k+1,q+(q~=5),depth+1);
    r=[r right {op}]; ar=[ar ra 2];
end
end
