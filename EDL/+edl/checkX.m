function x=checkX(m,x)
%% Validate a complete scenario before simulating it.
fn=fieldnames(m.variables);
assert(isstruct(x)&&isscalar(x)&&isequal(sort(fn),sort(fieldnames(x))),'Provide exactly the declared decisions.');
for j=1:numel(fn)
    k=fn{j}; b=m.variables.(k);v=x.(k);
    assert(isnumeric(v)&&isscalar(v)&&isfinite(v)&&isreal(v)&&double(v)>=b{1}&&double(v)<=b{2}&&...
        (~strcmp(b{3},'int')||v==fix(v)),['Outside decision bounds or type: ' k]);
    x.(k)=double(v);
end
end
