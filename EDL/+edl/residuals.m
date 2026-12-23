function g=residuals(m)
%% Convert a constraint into signed margins. Two inequalities enforce equality.
g={};
for j=1:numel(m.constraints)
    t=strtrim(m.constraints{j});
    assert(isrow(t) && ~isempty(t),'Each constraint needs one expression.');
    depth=cumsum((t=='(')-(t==')'));
    assert(all(depth>=0) && depth(end)==0,'Unbalanced parentheses in constraint.');
    while numel(t)>1 && t(1)=='(' && t(end)==')'
        if any(depth(1:end-1)==0),break;end
        t=strtrim(t(2:end-1));
        depth=cumsum((t=='(')-(t==')'));
    end
    %% Only the outer comparison determines the margin. Leave comparisons
    %% inside where(...) and arithmetic subexpressions to the expression parser.
    [a,b,ops]=regexp(t,'[<>=!~]+','start','end','match');
    outer=depth(a)==0;
    a=a(outer); b=b(outer); ops=ops(outer);
    if isempty(a)
        g{end+1}=t;
    else
        assert(numel(a)==1 && any(strcmp(ops{1},{'>=','<=','=='})), ...
            'Use one outer >=, <= or == comparison per constraint, or a signed margin.');
        lhs=t(1:a-1); rhs=t(b+1:end);
        if strcmp(ops{1},'<='), tmp=lhs; lhs=rhs; rhs=tmp; end
        h=['(' lhs ')-(' rhs ')']; g{end+1}=h;
        if strcmp(ops{1},'=='),g{end+1}=['-(' h ')'];end
    end
end
if ~isempty(m.objective2)
    t=sprintf('(%s)-(%.17g)',m.objective2,m.threshold);
    if strcmp(m.sense2,'min'),t=['-(' t ')'];end
    g{end+1}=t;
end
for j=1:numel(g), edl.expr(g{j}); end
end
