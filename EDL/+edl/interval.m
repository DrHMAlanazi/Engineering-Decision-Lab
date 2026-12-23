function [ci,sd,h]=interval(v,confidence)
%% Independent replication mean. Student-t is approximate for non-normal data.
validateattributes(v,{'numeric','logical'},{'vector','nonempty','real','finite'});
validateattributes(confidence,{'numeric'},{'scalar','real','finite','>',0,'<',1});
v=double(v(:)); n=numel(v);
if all(v==v(1))
    %% Summing repeated decimal values can create a spurious sample variance.
    ci=repmat(v(1),1,3); sd=0; h=0; return
end
%% Scale and recenter to retain precision for a large common offset.
[~,exponent]=log2(max(abs(v))); scale=pow2(exponent-1);
v=v/scale;
mu=mean(v); d=v-mu; shift=mean(d);
mu=scale*(mu+shift); sd=scale*(norm(d-shift)/sqrt(n-1));
t=betaincinv(1-double(confidence),(n-1)/2,.5);
h=sd*sqrt((n-1)*(1-t)/t/n);
ci=[mu,mu-h,mu+h];
if any(~isfinite(ci)), error('EDL:Interval','Nonfinite interval. Rescale the observations.'); end
end
