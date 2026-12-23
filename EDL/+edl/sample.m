function [y,stats] = sample(spec,n)
%% Draw from one continuous law with the current generator.
%% {normal,mean,sd}, {uniform,a,b}, {exp,mean,0}, {weibull,shape,scale}.
%% Diagnostics use known distribution parameters, not a fitted distribution.
if ~iscell(spec) || numel(spec)~=3 || ...
        ~((ischar(spec{1}) && isrow(spec{1})) || (isstring(spec{1}) && isscalar(spec{1})))
    error('EDL:Distribution','Specify {law, first parameter, second parameter}.');
end
law=char(spec{1}); a=spec{2}; b=spec{3};
validateattributes(a,{'numeric'},{'real','finite','scalar'});
validateattributes(b,{'numeric'},{'real','finite','scalar'});
validateattributes(n,{'numeric'},{'real','finite','scalar','integer','>=',1,'<=',1e6});
a=double(a); b=double(b); n=double(n);
u=min(max(rand(n,1),realmin),1-eps/2);
switch lower(law)
    case 'uniform'
        if b<=a, error('EDL:Uniform','A uniform upper endpoint must exceed its lower endpoint.'); end
        y=a+(b-a)*u;
        mu=a/2+b/2; sigma=(b-a)/sqrt(12);
        F=(y-a)/(b-a);
    case 'normal'
        if b<=0, error('EDL:Normal','Normal standard deviation must be positive.'); end
        y=a-b*sqrt(2)*erfcinv(2*u);
        mu=a; sigma=b;
        F=0.5*erfc(-(y-a)/(b*sqrt(2)));
    case 'exp'
        if a<=0 || b~=0, error('EDL:Exp','Use a positive exponential mean and a zero placeholder.'); end
        y=-a*log1p(-u);
        mu=a; sigma=a;
        F=-expm1(-y/a);
    case 'weibull'
        if min(a,b)<=0, error('EDL:Weibull','Weibull shape and scale must be positive.'); end
        y=b*(-log1p(-u)).^(1/a);
        %% Keep moments in log space. For concentrated Weibull laws expand
        %% exp(logGamma(1+2q)-2*logGamma(1+q))-1 through q^4, q=1/shape.
        q=1/a; g=gammaln(1+q);
        mu=exp(log(b)+g);
        if q<1e-4
            zeta3=1.2020569031595943;
            sigma=(mu*q)*sqrt(pi^2/6-2*zeta3*q+19*pi^4*q^2/360);
        else
            g2=gammaln(1+2*q);
            sigma=exp(log(b)+(g2+log(-expm1(2*g-g2)))/2);
        end
        F=-expm1(-(y/b).^a);
    otherwise
        error('EDL:Distribution','Unknown distribution %s.',law);
end
if any(~isfinite(y)) || ~isfinite(mu) || ~isreal(sigma) || ~isfinite(sigma) || any(~isfinite(F))
    error('EDL:Scale','Invalid distribution scale. Rescale the inputs.');
end
if nargout<2, return; end
%% Two-sided one-sample Kolmogorov statistic and approximate null tail.
%% Use the small-argument expansion to avoid cancellation near probability one.
F=sort(F); i=(1:n)';
D=max([max(i/n-F), max(F-(i-1)/n)]);
z=sqrt(n)*D;
j=(1:32)';
if z==0
    p=1;
elseif z<1
    p=1-sqrt(2*pi)/z*sum(exp(-((2*j-1).^2)*pi^2/(8*z^2)));
else
    p=2*sum((-1).^(j-1).*exp(-2*(j*z).^2));
end
rho=NaN;
if n>2
    h=u(1:end-1); k=u(2:end);
    h=h-mean(h); k=k-mean(k);
    den=norm(h)*norm(k);
    if den>0, rho=(h'*k)/den; end
end
%% Binary scaling protects the empirical moments from avoidable overflow.
peak=max(abs(y)); scale=1;
if peak>0, [~,exponent]=log2(peak); scale=pow2(exponent-1); end
z=y/scale; avg=mean(z); centered=z-avg; shift=mean(centered);
empiricalMean=scale*(avg+shift);
empiricalSD=scale*(norm(centered-shift)/sqrt(max(1,n-1)));
if ~isfinite(empiricalMean) || ~isfinite(empiricalSD)
    error('EDL:Scale','Invalid empirical moments. Rescale the inputs.');
end
stats=struct('law',law,'n',n,'expected',mu,'mean',empiricalMean,...
    'theoretical_sd',sigma,'sd',empiricalSD,'D',D,'KS',min(1,max(0,p)),...
    'lag',rho,'test','Approximate two-sided KS p; lag 1 of source uniforms');
end
