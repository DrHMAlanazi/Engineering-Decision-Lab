function [out,fig]=ECG_Week11(makePlot)
fig=[];
%% Equilibrium Monte Carlo for the cost criterion. Reuse each uniform across policies.
if nargin==0,makePlot=true;end
m=edl.model(15);c=m.constants;n=20000;D=c.D; K=1:D;
saved=rng;guard=onCleanup(@()rng(saved));
rng(70311,'twister');u=rand(n,1);
out=struct('model',m,'seed',70311,'N',n,'checkpoints',[500 2000 n]);
out.costs=zeros(n,D);out.exact=zeros(1,D);out.stationary=zeros(D,D+1);
out.expectedDown=zeros(1,D);out.checkpointCI=zeros(3,3,D);
for k=K
    w=[1 cumprod((D:-1:1)/c.life*c.repair./min(k,1:D))];
    prob=w/sum(w);out.stationary(k,:)=prob;
    out.expectedDown(k)=prob*(0:D)';
    out.exact(k)=k*c.wage+c.penalty*out.expectedDown(k);
    [~,s]=edl.exact(m,struct('k',k));
    assert(abs(s.cost-out.exact(k))<1e-9);
    cut=cumsum(prob);d=sum(u>cut(1:end-1),2);
    out.costs(:,k)=c.wage*k+c.penalty*d;
    for j=1:3
        out.checkpointCI(j,:,k)=edl.interval(out.costs(1:out.checkpoints(j),k),m.confidence);
    end
end
[~,out.kExact]=min(out.exact);
[~,out.kSample]=min(mean(out.costs));
out.paired21=edl.interval(out.costs(:,2)-out.costs(:,1),m.confidence);
out.exact21=out.exact(2)-out.exact(1);
out.breakEvenPenalty=c.wage/(out.expectedDown(1)-out.expectedDown(2));
fprintf('Equilibrium cost SAR/h for k=1..3: %.6f  %.6f  %.6f\n',out.exact);
fprintf('Exact choice %d. Sample choice %d. Exact C2-C1 %.6f.\n',out.kExact,out.kSample,out.exact21);
fprintf('Paired Monte Carlo C2-C1 = %.5f [%.5f, %.5f].\n',out.paired21);
fprintf('One vs two: equal expected cost at penalty %.6f SAR/device-hour.\n',out.breakEvenPenalty);
if makePlot
    fig=figure('Name','EE703   |   Equilibrium costs','Color','w');
    v=squeeze(out.checkpointCI(end,:,:))';
    errorbar(K(:),v(:,1),v(:,1)-v(:,2),v(:,3)-v(:,1),'o','LineWidth',1.6);hold on;
    plot(K,out.exact,'s','MarkerSize',8,'LineWidth',1.5);
    xlabel('Technicians');ylabel('Cost / SAR per hour');xticks(K);grid on;
    title('Equilibrium cost and pointwise 95% intervals');
    legend('Simulation','Exact','Location','best');
end
end
