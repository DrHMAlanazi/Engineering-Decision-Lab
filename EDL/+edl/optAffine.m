function [affine,rows,planes] = optAffine(m,names)
%% Propagate affine coefficients through the same expression grammar used for scoring.
%% Nonlinear or unsupported operations fall back to a general search.
d=numel(names);
affine=false;
rows=[];
planes=[];
if isfield(m,'callback') || ~isempty(m.chance.metric) || ~isempty(m.matrix) || ~isempty(m.events) || ~isempty(fieldnames(m.random))
    return
end
basis=eye(d+1);
env=struct();
for j=1:d
    env.(names{j})=basis(j,:);
end
cn=fieldnames(m.constants);
for j=1:numel(cn)
    env.(cn{j})=m.constants.(cn{j})*basis(end,:);
end
mn=fieldnames(m.metrics);
for j=1:numel(mn)
    env.(mn{j})=linearRow(m.metrics.(mn{j}),env,basis(end,:));
end
g=edl.residuals(m);
obj=linearRow(m.objective,env,basis(end,:));
if strcmp(m.sense,'max'), obj=-obj; end
affine=~isempty(obj);
for j=1:numel(g)
    q=linearRow(g{j},env,basis(end,:));
    if ~isempty(q)
        planes=[planes; q]; %#ok<AGROW>
    else
        affine=false;
    end
end
if affine, rows=[obj;planes]; end
end

function row=linearRow(form,env,one)
row=[];
code=edl.expr(form);
st=zeros(numel(code.tokens),numel(one));
top=0;
for j=1:numel(code.tokens)
    tok=code.tokens{j};
    v=code.num(j);
    if isfinite(v)
        top=top+1;
        st(top,:)=one*v;
    elseif code.arity(j)==1 && (strcmp(tok,'neg') || strcmp(tok,'pos'))
        if top<1, return; end
        if strcmp(tok,'neg'), st(top,:)=-st(top,:); end
    elseif any(strcmp(tok,{'+','-','*','/'}))
        if top<2, return; end
        a=st(top-1,:);
        b=st(top,:);
        top=top-1;
        switch tok
            case '+'
                z=a+b;
            case '-'
                z=a-b;
            case '*'
                if ~any(a(1:end-1))
                    z=a(end)*b;
                elseif ~any(b(1:end-1))
                    z=b(end)*a;
                else
                    return
                end
            case '/'
                if any(b(1:end-1)) || b(end)==0, return; end
                z=a/b(end);
        end
        st(top,:)=z;
    elseif code.arity(j)==0 && isfield(env,tok) && ~isempty(env.(tok))
        top=top+1;
        st(top,:)=env.(tok);
    else
        return
    end
    if any(~isfinite(st(top,:))), return; end
end
if top==1, row=st(1,:); end
end
