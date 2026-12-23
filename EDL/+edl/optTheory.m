function t=optTheory(m,names,lo,hi,integers,planes,point,feasible)
%% Interpret the signed minimization objective. KKT diagnostics are not solver flags.
t=struct('curvature','unclassified','convexProblem',[],'hessian',[], ...
    'gradient',[],'active',[],'multipliers',[],'stationarity',[], ...
    'complementarity',[],'gapBound',[],'note','No deterministic quadratic proof available.');
d=numel(names);
if d==0 || d>64 || isfield(m,'callback') || ~isempty(m.chance.metric) || ~isempty(fieldnames(m.random)) || ...
        ~isempty(m.events) || ~isempty(m.matrix)
    return
end
%% A polynomial is represented by [x;1]'' Q [x;1] with symmetric Q.
unit=zeros(d+1); unit(end,end)=1;
env=struct();
for j=1:d
    a=zeros(d+1); a(end,j)=0.5; a(j,end)=0.5;
    env.(names{j})=a;
end
cn=fieldnames(m.constants);
for j=1:numel(cn)
    env.(cn{j})=m.constants.(cn{j})*unit;
end
mn=fieldnames(m.metrics);
for j=1:numel(mn)
    env.(mn{j})=polynomial(m.metrics.(mn{j}),env,unit);
end
Q=polynomial(m.objective,env,unit);
if isempty(Q) || any(~isfinite(Q(:))), return; end
if strcmp(m.sense,'max'), Q=-Q; end
H=2*Q(1:d,1:d);
grad=H*point(:)+2*Q(1:d,end);
if any(~isfinite([H(:);grad])), return; end
t.hessian=H;
t.gradient=grad;
e=eig(H);
if ~any(H(:))
    t.curvature='affine';
elseif min(e)>=0
    t.curvature='convex';
elseif max(e)<=0
    t.curvature='concave';
else
    t.curvature='indefinite';
end
if size(planes,1)~=numel(edl.residuals(m))
    t.note='Signed objective classified. Constraint geometry unknown.';
    return
end
if any(integers)
    t.note='Signed objective classified. Integrality precludes a continuous KKT check.';
    return
end
t.convexProblem=min(e)>=0;
if ~feasible || ~t.convexProblem
    t.note='KKT bound requires a feasible continuous convex model with affine constraints.';
    return
end
%% Rows are signed margins >=0 in residual order, then lower and upper bounds.
if isempty(planes), planes=zeros(0,d+1); end
A=[planes(:,1:d);eye(d);-eye(d)];
b=[planes(:,end);-lo(:);hi(:)];
slack=A*point(:)+b;
act=find(slack<=max(1e-8,m.search.tolerance).*(1+abs(b)));
mu=zeros(size(slack));
res=grad;
%% Coordinate minimization of ||gradient - A' * mu|| with nonnegative multipliers.
for sweep=1:500
    old=res;
    for j=act(:).'
        a=A(j,:);
        if a*a.'==0, continue; end
        new=max(0,mu(j)+a*res/(a*a.'));
        res=res-(new-mu(j))*a.';
        mu(j)=new;
    end
    if norm(old-res,Inf)<=1e-12*(1+norm(grad,Inf)), break; end
end
t.active=act;
t.multipliers=mu;
t.stationarity=norm(grad-A.'*mu,Inf);
t.complementarity=norm(mu.*slack,Inf);
%% For any mu>=0, a tangent of the convex Lagrangian bounds the optimum below.
%% Minimizing that tangent on the box yields an upper bound on the objective gap.
res=grad-A.'*mu;
if all(slack>=-128*eps(max(1,abs(b))))
    t.gapBound=max(0,mu.'*slack-sum(min(res.*(lo(:)-point(:)),res.*(hi(:)-point(:)))));
end
t.note=['Signed minimization objective. Multipliers follow signed residuals, lower bounds, ' ...
    'upper bounds. The tangent gap is a numerical diagnostic for the mathematical model.'];
end

function q=polynomial(s,env,unit)
q=[];
code=edl.expr(s);
st=cell(1,numel(code.tokens));
top=0;
for j=1:numel(code.tokens)
    tok=code.tokens{j};
    if code.arity(j)==0
        if isfinite(code.num(j))
            z=code.num(j)*unit;
        elseif isfield(env,tok)
            z=env.(tok);
        else
            return
        end
    elseif code.arity(j)==1
        if strcmp(tok,'neg'), z=-st{top};
        elseif strcmp(tok,'pos'), z=st{top};
        else, return; end
    elseif code.arity(j)==2
        a=st{top-1}; b=st{top};
        switch tok
            case '+', z=a+b;
            case '-', z=a-b;
            case '*', z=product(a,b);
            case '/'
                if nnz(b)~=1 || b(end,end)==0, return; end
                z=a/b(end,end);
            case '^'
                if nnz(b)~=1 || b(end,end)~=2, return; end
                z=product(a,a);
            otherwise, return
        end
    else
        return
    end
    if isempty(z) || any(~isfinite(z(:))), return; end
    top=top+1-code.arity(j);
    st{top}=z;
end
if top==1, q=st{1}; end
end

function z=product(a,b)
if nnz(a)==(a(end,end)~=0)
    z=a(end,end)*b;
elseif nnz(b)==(b(end,end)~=0)
    z=b(end,end)*a;
elseif nnz(a(1:end-1,1:end-1))==0 && nnz(b(1:end-1,1:end-1))==0
    u=a(:,end); u(1:end-1)=2*u(1:end-1);
    v=b(:,end); v(1:end-1)=2*v(1:end-1);
    z=(u*v.'+v*u.')/2;
else
    z=[];
end
end
