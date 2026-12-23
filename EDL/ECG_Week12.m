function [results,fig]=ECG_Week12(makePlot)
fig=[];
%% ECG_Week12(true) reproduces the EE703 fleet benchmark with one four-panel figure.
%% ECG_Week12(false) returns the same full results without opening a graphics window.
%% The target is a mean time fraction. Attainment is a separate path-level statistic.
%% All examples use synthetic teaching data. No external toolbox is required.
if nargin<1, makePlot=true; end
m=edl.model(1); m.runs=50000;
D=m.constants.D; L=m.constants.life; R=m.constants.repair;
assert(D==3 && m.duration==24 && m.warmup==0 && L==8 && R==2 ...
    && m.threshold==0.8 && m.confidence==0.95 && m.states.down(1)==0,'Restore the original ECG benchmark.');
counts=[1000 10000 50000];
K=1:3; alpha=1-m.confidence; tau=m.threshold;
results=struct('model',m,'replications',m.runs,'threshold',tau,'checkpoints',counts);
results.checkpointColumns={'n','mean','lower','upper','halfWidth','absoluteError','attainment','sampleSD'};
results.summaryColumns={'technicians','exact24h','steady','sampleMean','lower','upper','attainment','hitLower','hitUpper'};
results.summary=zeros(numel(K),numel(results.summaryColumns));
fprintf('\nEE703   |   ECG fleet   |   %d independent days per staffing level\n',m.runs);
fprintf(' k   Exact 24 h   Steady   Simulated mean [95%% CI]     Days reaching 80%% [95%% CI]\n');
for k=K
    seed=703120+k;
    started=tic;
    r=edl.evaluate(m,struct('k',k),m.runs,seed,true);
    seconds=toc(started);
    a=r.run.samples.availability(:);
    w=r.run.exact.availability; s=r.steady.availability;
    ci=r.intervals.availability; hits=sum(a>=tau);
    est=hits/m.runs;
    %% Exact two-sided Clopper-Pearson interval for the fraction of successful days.
    lo=0; hi=1;
    if hits>0, lo=betaincinv(alpha/2,hits,m.runs-hits+1); end
    if hits<m.runs, hi=betaincinv(1-alpha/2,hits+1,m.runs-hits); end
    %% Cross-check the general solver against a separately derived birth-death model.
    [sCheck,wCheck,statDist]=birthDeath(D,k,L,R,m.duration);
    assert(abs(sCheck-s)<1e-10 && abs(wCheck-w)<1e-10,'Independent availability check failed.');
    C=zeros(numel(counts),numel(results.checkpointColumns));
    for j=1:numel(counts)
        n=counts(j); v=a(1:n); [b,sd,h]=edl.interval(v,m.confidence);
        C(j,:)=[n,b,h,abs(b(1)-w),mean(v>=tau),sd];
    end
    results.staff(k)=struct('k',k,'seed',seed,'seconds',seconds,'window',w,'steady',s,...
        'meanCI',ci,'hits',hits,'hitRate',est,'hitCI',[lo hi],'stationary',statDist,...
        'independentWindow',wCheck,'independentSteady',sCheck,'checkpoints',C,...
        'meanQueue',r.run.exact.queue,'steadyQueue',r.steady.queue,...
        'availability',a,'queue',r.run.samples.queue,'trace',r.run.trace);
    results.summary(k,:)=[k w s ci est lo hi];
    fprintf('%2d    %7.3f%%  %7.3f%%   %7.3f%% [%6.3f, %6.3f]   %6.2f%% [%5.2f, %5.2f]\n',...
        k,100*w,100*s,100*ci(1),100*ci(2),100*ci(3),100*est,100*lo,100*hi);
end
%% Enumeration at fixed thresholds. NaN means none of k=1..3 meets the target.
targets=[0.75 0.80 0.812 0.90 0.99];
decisions=nan(numel(targets),3); decisions(:,1)=targets(:);
for j=1:numel(targets)
    for col=2:3
        idx=find(results.summary(:,col)>=targets(j)-32*eps,1);
        if ~isempty(idx), decisions(j,col)=K(idx); end
    end
end
results.decisionColumns={'target','minimum24h','minimumSteady'};
results.decisions=decisions;
results.kWindow=decisions(2,2); results.kSteady=decisions(2,3);
assert(results.kWindow==2 && results.kSteady==3,'Unexpected benchmark decisions.');
%% In steady state only the MTTR / mean operating life ratio matters at fixed D and k.
%% A separate bisection in that ratio recovers both maintenance boundaries.
bound=zeros(0,6);
for d=[3 4 6 10]
    for k=1:d
        for t=targets
            low=0; high=1;
            while birthDeath(d,k,1,high)>t, high=high*2; end
            for step=1:52
                ratio=(low+high)/2;
                if birthDeath(d,k,1,ratio)>=t, low=ratio; else, high=ratio; end
            end
            bound(end+1,:)=[d k t birthDeath(d,k,L,R) L*low R/low]; %#ok<AGROW>
        end
    end
end
results.boundaryColumns={'devices','technicians','target','baseSteady','maxRepairHours','minLifeHours'};
results.boundaries=bound;
row=bound(:,1)==D & bound(:,2)==2 & bound(:,3)==tau;
results.maxRepair=bound(row,5);results.minLife=bound(row,6);
assert(abs(results.maxRepair-1.961950797802)<1e-9,'Unexpected MTTR threshold.');
fprintf('Minimum staff for a mean of 80%%: %d on day one, %d in steady state.\n',results.kWindow,results.kSteady);
fprintf('Two staff, steady state: repair <= %.9f h at life %.1f h, or life >= %.9f h at repair %.1f h.\n',...
    results.maxRepair,L,results.minLife,R);
fprintf('Intervals are pointwise. Nested checkpoint prefixes are correlated.\n');
repairGrid=linspace(1.6,2.25,131)';
curves=zeros(numel(repairGrid),3);
for k=K
    for j=1:numel(repairGrid)
        curves(j,k)=birthDeath(D,k,L,repairGrid(j));
    end
end
results.repairHours=repairGrid; results.steadyByRepair=curves;
if makePlot, fig=drawSummary(results); end
end

function [ss,w,statDist]=birthDeath(D,k,L,R,T)
%% Dynamic failure rates and capped repair rates imply a stationary product formula.
i=(0:D)'; lam=(D-i)/L; mu=min(i,k)/R;
statDist=[1;cumprod(lam(1:end-1)./mu(2:end))]; statDist=statDist'/sum(statDist);
reward=1-i/D; ss=statDist*reward;
if nargout<2, return; end
%% Solve Q*u = reward - ss with a pinned component. The time integral follows
%% from the derivative of exp(Q*t)*u and the all-working initial condition.
Q=diag(lam(1:end-1),1)+diag(mu(2:end),-1)-diag(lam+mu);
u=[Q(1:D,1:D)\(reward(1:D)-ss);0];
p0=[1 zeros(1,D)];
w=ss+(p0*expm(T*Q)-p0)*u/T;
end

function fig=drawSummary(s)
%% Colors distinguish the finite horizon, steady operation, and reference lines.
dark=[.08 .20 .32]; teal=[.02 .48 .47]; rust=[.76 .32 .10]; gray=[.39 .44 .5];
colors=[dark;teal;rust]; q=s.summary; v=q(:,1); t=100*s.threshold;
fig=figure('Name','EE703 | ECG maintenance','NumberTitle','off','Color','w',...
    'Units','pixels','Position',[60 50 1120 740],'PaperPositionMode','auto');
subplot(2,2,1); hold on
plot([.6 3.4],[t t],'--','Color',gray,'HandleVisibility','off');
p=plot(v,100*q(:,2),'-o','Color',dark,'MarkerFaceColor',dark,'LineWidth',1.8);
b=plot(v,100*q(:,3),'-s','Color',teal,'MarkerFaceColor',teal,'LineWidth',1.8);
h=errorbar(v+.045,100*q(:,4),100*(q(:,4)-q(:,5)),100*(q(:,6)-q(:,4)),...
    'k.');
set(h,'LineWidth',1.25,'HandleVisibility','off');
title('A   Mean fleet availability'); ylabel('Availability (%)');
xlabel('Technicians'); xlim([.6,3.4]); ylim([72 84]); set(gca,'XTick',v');
legend([p b],{'First day','Steady state'},'Location','southeast'); stylePanel(dark);
subplot(2,2,2);
bar(v,100*q(:,7),.5,'FaceColor',teal,'EdgeColor','none');hold on
h=errorbar(v,100*q(:,7),100*(q(:,7)-q(:,8)),100*(q(:,9)-q(:,7)),'k.');
set(h,'LineWidth',1.1);
for j=1:3
    text(v(j),100*q(j,9)+3,sprintf('%.2f%%',100*q(j,7)),...
        'HorizontalAlignment','center','FontWeight','bold','Color',dark);
end
title('B   Days meeting the 80% threshold'); ylabel('Observed share (%)');
xlabel('Technicians'); ylim([0 100]);set(gca,'XTick',v');stylePanel(dark);
subplot(2,2,3); hold on
for k=1:3
    C=s.staff(k).checkpoints;
    plot(C(:,1),100*C(:,5),'-o','Color',colors(k,:),'LineWidth',1.6,'MarkerSize',4);
end
set(gca,'XScale','log','YScale','log');title('C   Precision of the simulated mean');
xlabel('Independent replications');ylabel('95% half-width (percentage points)');
legend({'1 technician','2 technicians','3 technicians'},'Location','southwest');stylePanel(dark);
subplot(2,2,4);hold on
for k=1:3
    plot(s.repairHours,100*s.steadyByRepair(:,k),'Color',colors(k,:),'LineWidth',1.8);
end
plot([min(s.repairHours) max(s.repairHours)],[t t],'--','Color',gray,'HandleVisibility','off');
plot(s.maxRepair,t,'o','MarkerFaceColor','w','MarkerEdgeColor',dark,'LineWidth',1.5,'HandleVisibility','off');
text(s.maxRepair+.016,t+.8,sprintf('%.4f h',s.maxRepair),'Color',dark,'FontWeight','bold');
title('D   Repair-time sensitivity');xlabel('Mean repair time (h)');
ylabel('Steady availability (%)');legend({'1 technician','2 technicians','3 technicians'},'Location','southwest');stylePanel(dark);
end

function stylePanel(ink)
grid on; box off
set(gca,'FontName','Helvetica','FontSize',10,'LineWidth',.8,'XColor',ink,'YColor',ink);
end
