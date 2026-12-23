function [plans,note] = optLinear(rows,lo,hi,integers,tol,budget)
%% Solve bounded affine models. Column 1:d contains slopes and d+1 the offset.
%% Budget counts candidate evaluations in the model, not solver iterations.
c=rows(1,1:end-1);
A=-rows(2:end,1:end-1);
b=rows(2:end,end);
plans=struct('point',{},'method',{},'bound',{},'proven',{});
note='';
try
    if any(integers) && exist('intlinprog','file')==2
        options=optimoptions('intlinprog','Display','off','MaxTime',10, ...
            'RelativeGapTolerance',0,'AbsoluteGapTolerance',0);
        [x,~,flag]=intlinprog(c(:),find(integers),A,b,[],[],lo(:),hi(:),options);
        if ~isempty(x)
            plans(end+1)=makePlan(x(:).','intlinprog',[],flag==1);
        end
    elseif ~any(integers) && exist('linprog','file')==2
        options=optimoptions('linprog','Display','none');
        [x,~,flag,~,lambda]=linprog(c(:),A,b,[],[],lo(:),hi(:),options);
        if ~isempty(x)
            bound=[];
            if flag==1 && isstruct(lambda) && isfield(lambda,'ineqlin')
                bound=lowerBound(c,A,b,lambda.ineqlin,lo,hi);
            end
            plans(end+1)=makePlan(x(:).','linprog',bound,false);
        end
    end
catch problem
    note=['Optional solver unavailable: ' problem.message];
end

%% Enumerate active sets for small continuous LPs and mixed-integer slices.
%% A proof for a mixed problem requires a bound for every slice.
free=find(~integers & hi>lo);
fixed=setdiff(1:numel(lo),free);
counts=hi(fixed)-lo(fixed)+1;
total=prod(counts);
d=numel(free);
if total>min(4096,budget), return; end
Af=[A(:,free);eye(d);-eye(d)];
k=size(Af,1);
if d==0 || total*round(exp(gammaln(k+1)-gammaln(d+1)-gammaln(k-d+1)))>8000
    return
end
sets=nchoosek(1:k,d);
best=Inf;
winner=[];
globalBound=Inf;
for j=0:total-1
    x=lo;
    idx=j;
    for h=1:numel(fixed)
        x(fixed(h))=lo(fixed(h))+mod(idx,counts(h));
        idx=floor(idx/counts(h));
    end
    xf=reshape(x(fixed),[],1);
    rhs=b-A(:,fixed)*xf;
    rhs=[rhs;hi(free).';-lo(free).'];
    if any(all(Af==0,2) & rhs < -tol), continue; end
    sliceBound=c(free)*lo(free).'+min(c(free),0)*(hi(free)-lo(free)).';
    for r=1:size(sets,1)
        active=sets(r,:);
        B=Af(active,:);
        if rcond(B)<1e-12, continue; end
        z=B\rhs(active);
        if ~all(isfinite(z)) || any(Af*z-rhs > 64*eps(max(1,abs(rhs)))), continue; end
        x(free)=z.';
        val=c*x.';
        if val<best
            best=val;
            winner=x;
        end
        mu=-(B.'\c(free).');
        candidate=lowerBound(c(free),B,rhs(active),mu,lo(free),hi(free));
        sliceBound=max(sliceBound,candidate);
    end
    globalBound=min(globalBound,sliceBound+reshape(c(fixed),1,[])*xf);
end
if ~isempty(winner)
    plans(end+1)=makePlan(winner,'LP vertices',globalBound,false);
end
end

function bound=lowerBound(c,A,b,mu,lo,hi)
%% Any nonnegative multiplier yields a valid Lagrangian lower bound in the box.
if isempty(mu), mu=zeros(0,1); else, mu=max(0,mu(:)); end
reduced=c+mu.'*A;
bound=max(reduced,0)*lo(:)+min(reduced,0)*hi(:)-mu.'*b;
end

function p=makePlan(point,method,bound,proof)
p=struct('point',point,'method',method,'bound',bound,'proven',proof);
end
