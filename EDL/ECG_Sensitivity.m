function [outDir,figs]=ECG_Sensitivity(parent)
%% EE703 | ECG maintenance sensitivity and exact staffing decisions
%% Self-contained MATLAB function (R2022b or newer recommended; base MATLAB only).
%% Read-only model source:
%% https://github.com/DrHMAlanazi/ee703-output/blob/main/cases.json
%% Source blob SHA: 9ad14bafcd30e09c87ce0a820b0bb4ea10118d96
%% Assumptions: identical independent exponential operating lifetimes and
%% repair durations; one technician per repair; shared repair pool.
%% B = mean operating time before failure (hours); R = active repair time (hours).
%% D = total devices; k = technicians; d = number of failed devices.
%% Availability = expected fraction of functioning devices, NOT P(all working).
%% Outputs are saved locally in a new folder returned as outDir; no repository writes.

%% Project edition preserves caller variables and existing figures.
D = 3; B = 8; R = 2; target = 0.80; T = 24;
kList = 1:D;
if nargin==0,parent=pwd;end
assert(isfolder(parent),'Select a valid folder.');
outDir = tempname(parent);
if ~isfolder(outDir), mkdir(outDir); end
colors = [0.13 0.32 0.56; 0.06 0.56 0.43; 0.88 0.43 0.14];
%% Figure defaults are scoped below to avoid modifying the session.

%% 1. Exact long-run solution, independent generator check, finite-horizon average
baseline = zeros(D,8);
for k = kList
    [A,p,queue] = steady(D,k,B,R);
    Q = generator(D,k,B,R);
    M = Q'; M(end,:) = 1;
    rhs = zeros(D+1,1); rhs(end) = 1;
    pCheck = M\rhs;
    assert(norm(pCheck-p(:),1)<1e-10,'Stationary solution mismatch.');
    assert(norm(p*Q,inf)<1e-10,'Stationary balance failed.');
    [avg24,end24] = transient(D,k,B,R,T);
    rMax = B*rhoLimit(D,k,target);
    bMin = R/rhoLimit(D,k,target);
    baseline(k,:) = [k,100*A,100*avg24,100*end24,queue,rMax,bMin,60*(R-rMax)];
end
tbl = array2table(baseline,'VariableNames',{'Technicians','Asteady_pct',...
    'Aavg24_pct','Aend24_pct','MeanQueue','MaxMTTR_h','MinMTBF_h','RepairReduction_min'});
disp(tbl);
writetable(tbl,fullfile(outDir,'baseline.csv'));

%% Independent check on the known three-device, two-technician polynomial.
%% rho = R/B; weights = [1, 3*rho, 3*rho^2, 1.5*rho^3].
%% A = (1 + 2*rho + rho^2)/(1 + 3*rho + 3*rho^2 + 1.5*rho^3).
%% At A=0.8, solve 6*rho^3 + 7*rho^2 + 2*rho - 1 = 0.
rootsCheck = roots([6 7 2 -1]);
rhoRoot = real(rootsCheck(abs(imag(rootsCheck))<1e-10 & real(rootsCheck)>0));
rhoStar = rhoLimit(D,2,target);
assert(numel(rhoRoot)==1 && abs(rhoRoot-rhoStar)<1e-10);
Rstar = B*rhoStar; Bstar = R/rhoStar;
assert(abs(steady(D,2,B,Rstar)-target)<1e-10);
assert(minStaff(D,B,R,target)==3);
assert(minStaff(D,B,0.99*Rstar,target)==2);
assert(minStaff(D,B,R,0.81)==0);
fprintf('\nMax MTTR with 2 techs = %.10f h (%.8f min)\n',Rstar,Rstar*60);
fprintf('Required reduction = %.8f min (%.6f %%)\n',60*(R-Rstar),100*(R-Rstar)/R);
fprintf('Min MTBF with 2 techs = %.10f h\n',Bstar);
fprintf('Minimum staffing: steady = %d; first 24h = %d\n',...
    minStaff(D,B,R,target),find(baseline(:,3)>=100*target,1));

%% 2. Local sensitivity: derivative with respect to log(R/B) = -Var(d)/D.
[A0,p0] = steady(D,2,B,R);
d = 0:D; vd = sum(p0.*d.^2)-sum(p0.*d)^2;
dAdR = -vd/(D*R); dAdB = vd/(D*B);
fprintf('At baseline k=2: dA/dMTTR = %.8f /h; dA/dMTBF = %.8f /h\n',dAdR,dAdB);
fprintf('A with R=1.90 h, B=8 h: %.6f %%\n',100*steady(D,2,B,1.9));
fprintf('A with R=1.80 h, B=8 h: %.6f %%\n',100*steady(D,2,B,1.8));

%% 3. One-variable sensitivity ranges (chosen for exploration, not new observations).
Rgrid = linspace(0.1,4,200);
Bgrid = linspace(4,16,200);
tGrid = linspace(0,T,121);
A_R = zeros(D,numel(Rgrid)); A_B = zeros(D,numel(Bgrid));
A_t = zeros(D,numel(tGrid));
for k = kList
    A_R(k,:) = arrayfun(@(x) steady(D,k,B,x),Rgrid);
    A_B(k,:) = arrayfun(@(x) steady(D,k,x,R),Bgrid);
    for j = 1:numel(tGrid)
        [~,A_t(k,j)] = transient(D,k,B,R,tGrid(j));
    end
end
fig1 = figure('Color','w','defaultAxesFontSize',11,'defaultLineLineWidth',1.8,'Position',[50 50 1300 850]);
tiledlayout(2,2,'TileSpacing','compact','Padding','compact');
nexttile; hold on; grid on;
for k=kList, plot(Rgrid,100*A_R(k,:),'Color',colors(k,:)); end
yline(100*target,'k--','Target'); xline(R,'k:','Original');
plot(Rstar,100*target,'o','Color',colors(2,:),'MarkerFaceColor',colors(2,:));
xlabel('MTTR (h)'); ylabel('Steady availability (%)'); title('A | Repair time sensitivity');
legend('1 technician','2 technicians','3 technicians','Location','southwest');
nexttile; hold on; grid on;
for k=kList, plot(Bgrid,100*A_B(k,:),'Color',colors(k,:)); end
yline(100*target,'k--','Target'); xline(B,'k:','Original');
plot(Bstar,100*target,'o','Color',colors(2,:),'MarkerFaceColor',colors(2,:));
xlabel('MTBF (h)'); ylabel('Steady availability (%)'); title('B | Operating lifetime sensitivity');
nexttile; hold on; grid on;
for k=kList, plot(tGrid,100*A_t(k,:),'Color',colors(k,:)); end
yline(100*target,'k--','Target');
xlabel('Elapsed time (h)'); ylabel('Instantaneous expected availability (%)');
title('C | All devices initially up');
nexttile;
hold on; grid on;
for k=kList, plot([k k],baseline(k,2:3),'Color',[.7 .75 .78],'HandleVisibility','off'); end
plot(kList-.025,baseline(:,2),'o','Color',colors(1,:),'MarkerFaceColor',colors(1,:));
plot(kList+.025,baseline(:,3),'o','Color',colors(2,:),'MarkerFaceColor',colors(2,:));
yline(100*target,'k--','Target'); ylim([70 86]); xlim([.7 3.3]); xticks(kList);
xlabel('Technicians'); ylabel('Availability (%)');
title('D | Steady state versus first 24 h average');
legend('Steady state','First 24 h','Location','northwest');
sgtitle('ECG maintenance | Availability sensitivity','FontWeight','bold');
savefig(fig1,fullfile(outDir,'01_availability.fig'));
%% Render directly from the model when the web client cannot provide a graphics context.
cloud=isfolder('/MATLAB Drive') && usejava('jvm');
pdfPath=fullfile(outDir,'ECG_sensitivity_figures.pdf');
png1=fullfile(outDir,'01_availability.png');
if ~cloud
    try
        exportgraphics(fig1,png1,'Resolution',200);
        exportgraphics(fig1,pdfPath,'ContentType','vector');
    catch err
        if ~usejava('jvm'), rethrow(err); end
        warning('ECG:Export','Using software rendering. %s',err.message);
        cloud=true;
    end
end
if cloud
    renderPage(png1,1,colors,{Rgrid,Bgrid,tGrid,kList},...
        {100*A_R,100*A_B,100*A_t,baseline(:,2:3)'},B,R,target,Rstar,Bstar);
end

%% 4. Decision boundaries: maximum MTTR by target and fleet size.
targets = [0.70 0.75 0.80 0.85 0.90 0.95 0.99];
targetTable = zeros(numel(targets),D+1); targetTable(:,1) = 100*targets(:);
for k=kList
    targetTable(:,k+1) = B*arrayfun(@(a) rhoLimit(D,k,a),targets(:));
end
targetTbl = array2table(targetTable,'VariableNames',{'Target_pct','MTTR_k1_h','MTTR_k2_h','MTTR_k3_h'});
disp(targetTbl); writetable(targetTbl,fullfile(outDir,'target_limits.csv'));

fleet = 1:20; maxK = 5;
fleetA = zeros(numel(fleet),maxK); fleetR = fleetA;
for i=1:numel(fleet)
    for k=1:maxK
        fleetA(i,k) = steady(fleet(i),k,B,R);
        fleetR(i,k) = B*rhoLimit(fleet(i),k,target);
    end
end
fleetTbl = array2table([fleet(:) 100*fleetA fleetR], 'VariableNames',...
 {'Devices','A_k1_pct','A_k2_pct','A_k3_pct','A_k4_pct','A_k5_pct',...
 'Rmax_k1_h','Rmax_k2_h','Rmax_k3_h','Rmax_k4_h','Rmax_k5_h'});
disp(fleetTbl); writetable(fleetTbl,fullfile(outDir,'fleet_limits.csv'));

%% 5. Decision map: no feasible staffing when MTBF/(MTBF+MTTR) < target.
%% Precompute a monotone staffing threshold for each device count and k.
Rmap = linspace(0.1,2.6,251); Kmap = zeros(numel(fleet),numel(Rmap));
for i=1:numel(fleet)
    n = fleet(i);
    limits = B*arrayfun(@(k) rhoLimit(n,k,target),1:n);
    for j=1:numel(Rmap)
        if Rmap(j)>=B*(1/target-1)-1e-12
            Kmap(i,j) = minStaff(n,B,Rmap(j),target);
        else
            k = find(Rmap(j)<=limits,1,'first');
            if ~isempty(k), Kmap(i,j)=k; end
        end
    end
end
aGrid = linspace(.65,.98,160);
fig2 = figure('Color','w','defaultAxesFontSize',11,'defaultLineLineWidth',1.8,'Position',[50 50 1300 850]);
tiledlayout(2,2,'TileSpacing','compact','Padding','compact');
nexttile; hold on; grid on;
limitsA=zeros(D,numel(aGrid));
for k=kList
    limitsA(k,:)=B*arrayfun(@(a) rhoLimit(D,k,a),aGrid);
    plot(100*aGrid,limitsA(k,:),'Color',colors(k,:));
end
xline(100*target,'k--'); yline(R,'k:');
xlabel('Required availability (%)'); ylabel('Maximum MTTR (h)');
title('E | Target versus repair-time limit');
legend('1 technician','2 technicians','3 technicians','Location','northeast');
nexttile; hold on; grid on;
extraColors = [colors; .48 .29 .68; .35 .37 .40];
for k=1:maxK
    plot(fleet,fleetR(:,k),'-o','Color',extraColors(k,:),'MarkerSize',3);
end
yline(R,'k:'); xlabel('ECG devices'); ylabel('Maximum MTTR (h)');
title('F | Fleet size at 80% target'); xticks(2:2:20);
legend('k=1','k=2','k=3','k=4','k=5','Location','southwest');
nexttile; hold on; grid on;
bPlot = linspace(4,16,200);
limitsB=zeros(D,numel(bPlot));
for k=kList
    limitsB(k,:)=bPlot*rhoLimit(D,k,target);
    plot(bPlot,limitsB(k,:),'Color',colors(k,:));
end
plot(B,R,'kp','MarkerFaceColor','k','MarkerSize',10);
plot(B,Rstar,'o','Color',colors(2,:),'MarkerFaceColor',colors(2,:));
xlabel('MTBF (h)'); ylabel('MTTR (h)'); title('G | Feasible below each staffing line');
legend('1 technician','2 technicians','3 technicians','Original','2-tech boundary','Location','northwest');
nexttile;
imagesc(Rmap,fleet,Kmap); axis xy;
cmap = [.82 .82 .82; parula(max(fleet))]; colormap(gca,cmap);
clim([-.5 max(fleet)+.5]); cb=colorbar; cb.Ticks=[0 1 5 10 15 20];
cb.TickLabels={'Infeasible','1','5','10','15','20'}; cb.Label.String='Minimum technicians';
hold on; plot(R,D,'kp','MarkerFaceColor','w','MarkerSize',11);
xlabel('MTTR (h), at MTBF = 8 h'); ylabel('ECG devices');
title('H | Minimum feasible staffing (80%)');
sgtitle('ECG maintenance | Staffing decision boundaries','FontWeight','bold');
savefig(fig2,fullfile(outDir,'02_decisions.fig'));
png2=fullfile(outDir,'02_decisions.png');
if ~cloud
    try
        exportgraphics(fig2,png2,'Resolution',200);
        exportgraphics(fig2,pdfPath,'ContentType','vector','Append',true);
    catch err
        if ~usejava('jvm'), rethrow(err); end
        warning('ECG:Export','Using software rendering. %s',err.message);
        cloud=true;
    end
end
if cloud
    renderPage(png2,2,extraColors,{100*aGrid,fleet,bPlot,Rmap},...
        {limitsA,fleetR',limitsB,Kmap},B,R,target,Rstar,Bstar);
    imagePDF(pdfPath,{png1,png2});
end
figs=[fig1 fig2];
fprintf('\nAll results saved to %s\n',outDir);

%% Local functions
end

function [A,p,Lq] = steady(D,k,B,R)
    assert(D>=1 && D==fix(D) && k>=1 && k==fix(k) && B>0 && R>=0);
    d=0:D; k=min(k,D);
    if R==0
        p=[1 zeros(1,D)]; A=1; Lq=0; return;
    end
    %% Log-domain recurrence avoids factorial overflow for larger fleets.
    logw=zeros(1,D+1);
    for j=1:D
        logw(j+1)=logw(j)+log(D-j+1)+log(R/B)-log(min(j,k));
    end
    w=exp(logw-max(logw)); p=w/sum(w);
    A=sum(p.*(1-d/D)); Lq=sum(p.*max(0,d-k));
end

function Q = generator(D,k,B,R)
    assert(R>0 && B>0);
    Q=zeros(D+1);
    for d=0:D
        i=d+1;
        if d<D, Q(i,i+1)=(D-d)/B; end
        if d>0, Q(i,i-1)=min(k,d)/R; end
        Q(i,i)=-sum(Q(i,:));
    end
end

function [avg,Aend] = transient(D,k,B,R,T)
    %% Exact integrated reward, avoiding inverse of singular generator.
    if T==0, avg=1; Aend=1; return; end
    Q=generator(D,k,B,R); reward=(1-(0:D)'/D);
    H=[Q reward; zeros(1,D+2)];
    E=expm(H*T);
    avg=E(1,end)/T;
    P=expm(Q*T); Aend=P(1,:)*reward;
end

function r = rhoLimit(D,k,a)
    %% Maximum R/B compatible with steady availability >= a.
    assert(a>0 && a<1);
    cap=1/a-1;
    if k>=D, r=cap; return; end
    lo=0; hi=cap;
    for i=1:80
        mid=(lo+hi)/2;
        if steady(D,k,1,mid)>=a, lo=mid; else, hi=mid; end
    end
    r=lo;
end

function kmin = minStaff(D,B,R,a)
    %% 0 is infeasible; a fleet cannot benefit from more than D technicians.
    rho=R/B; cap=1/a-1;
    if rho>cap+8*eps(max(1,cap)), kmin=0; return; end
    %% At the unlimited-repair ceiling, k<D is strictly insufficient
    %% (positive probability of a waiting job), even when rounding hides it.
    if abs(rho-cap)<=8*eps(max(1,cap)), kmin=D; return; end
    kmin=0;
    for k=1:D
        if rho<=rhoLimit(D,k,a), kmin=k; return; end
    end
end

function renderPage(path,page,colors,xx,yy,B,R,target,Rstar,Bstar)
%% Offscreen rendering uses the same arrays as the editable figures.
W=2400; H=1540; im=java.awt.image.BufferedImage(W,H,1);
g=im.createGraphics(); release=onCleanup(@() g.dispose());
g.setRenderingHint(java.awt.RenderingHints.KEY_ANTIALIASING,java.awt.RenderingHints.VALUE_ANTIALIAS_ON);
ink=[.09 .18 .28]; muted=[.28 .36 .44]; gridColor=[.87 .90 .93];
paint([1 1 1]); g.fillRect(0,0,W,H);
if page==1
    heading='Availability sensitivity';
    titles={'A    Repair time','B    Operating lifetime','C    All devices initially up','D    Steady state and first 24 h'};
    xlab={'MTTR (h)','MTBF (h)','Elapsed time (h)','Technicians'};
    ylab={'Steady availability (%)','Steady availability (%)','Expected availability (%)','Availability (%)'};
    xt={0:1:4,4:2:16,0:4:24,1:3}; yt={40:10:100,40:10:100,70:5:100,70:4:86};
    notes={sprintf('2-tech limit %.3f h',Rstar),sprintf('2-tech limit %.3f h',Bstar),...
        sprintf('Target %.0f%%',100*target),'Blue = steady, green = 24 h'};
else
    heading='Staffing decision boundaries';
    titles={'E    Target and repair limit','F    Fleet size','G    Feasible below each line','H    Minimum staffing'};
    xlab={'Required availability (%)','ECG devices','MTBF (h)','MTTR (h)'};
    ylab={'Maximum MTTR (h)','Maximum MTTR (h)','MTTR (h)','ECG devices'};
    xt={65:5:100,[1 4:4:20],4:2:16,[.1 .5 1 1.5 2 2.5]}; yt={0:1:5,0:.5:2,0:1:4,[1 5 10 15 20]};
    notes={'Reference at 80% and 2 h','Target 80%','Black dot = original','Grey = infeasible'};
end
label(['ECG maintenance   /   ' heading],62,73,43,1,0,ink);
label('Technicians',1320,69,28,1,0,muted);
for k=1:size(colors,1)
    u=1530+155*(k-1); paint(colors(k,:)); g.fillRect(u,49,62,8);
    label(num2str(k),u+78,65,29,1,0,ink);
end
for i=1:4
    j=i+4*(page-1); x=xx{i}; y=yy{i}; tx=xt{i}; ty=yt{i};
    L=150+1170*mod(i-1,2); top=250+700*floor((i-1)/2); w=985; h=438;
    xl=tx([1 end]); yl=ty([1 end]);
    if j==4, xl=[.5 3.5]; end
    if j==6, yl(2)=2.1; end
    if j==8, xl=x([1 end]); yl=[.5 size(y,1)+.5]; w=866; end
    X=@(a) round(L+w*(a-xl(1))/diff(xl));
    Y=@(a) round(top+h-h*(a-yl(1))/diff(yl));
    label(titles{i},L-72,top-81,34,1,0,ink);
    label(ylab{i},L,top-25,26,0,0,muted);
    label(notes{i},L+w,top-25,25,0,1,muted);
    label(xlab{i},L+w/2,top+h+94,27,1,.5,ink);
    g.setStroke(java.awt.BasicStroke(2));
    for a=tx
        paint(gridColor); g.drawLine(X(a),top,X(a),top+h);
        label(num2str(a),X(a),top+h+41,26,0,.5,muted);
    end
    for a=ty
        paint(gridColor); g.drawLine(L,Y(a),L+w,Y(a));
        label(num2str(a),L-18,Y(a)+9,26,0,1,muted);
    end
    paint(muted); g.drawRect(L,top,w,h);
    if j==8
        %% Draw contiguous runs of identical staffing values, including infeasible cells.
        cmap=[.82 .82 .82; parula(size(y,1))]; edges=X([x(1) (x(1:end-1)+x(2:end))/2 x(end)]);
        for n=1:size(y,1)
            cuts=[1 find(diff(y(n,:))~=0)+1 numel(x)+1];
            for t=1:numel(cuts)-1
                c=cuts(t); paint(cmap(1+y(n,c),:));
                g.fillRect(edges(c),Y(n+.5),edges(cuts(t+1))-edges(c),Y(n-.5)-Y(n+.5));
            end
            paint(cmap(n+1,:)); g.fillRect(L+w+22,Y(n+.5),32,Y(n-.5)-Y(n+.5));
            if ismember(n,ty), label(num2str(n),L+w+66,Y(n)+9,24,0,0,muted); end
        end
        dot(X(R),Y(size(yy{3},1)),ink,23); dot(X(R),Y(size(yy{3},1)),[1 1 1],13);
        continue
    end
    paint(muted);
    if j<=6
        ref=R; if j<=4, ref=100*target; end
        for d=0:24:w-14, g.drawLine(L+d,Y(ref),L+d+14,Y(ref)); end
    end
    if ismember(j,[1 2 5])
        refs=[R B 0 0 100*target]; u=X(refs(j));
        for d=0:18:h-8, g.drawLine(u,top+d,u,top+d+8); end
    end
    g.setStroke(java.awt.BasicStroke(5));
    if j==4
        offsets=[43 -20];
        for k=x
            u=X(k); v=Y(y(:,k)); paint(gridColor); g.drawLine(u,v(1),u,v(2));
            for s=1:2
                dot(u,v(s),colors(s,:),22);
                label(sprintf('%.2f%%',y(s,k)),u,v(s)+offsets(s),24,1,.5,colors(s,:));
            end
        end
    else
        for k=size(y,1):-1:1
            paint(colors(k,:)); g.drawPolyline(int32(X(x)),int32(Y(y(k,:))),int32(numel(x)));
        end
        if j==1, dot(X(Rstar),Y(100*target),colors(2,:),20); end
        if j==2, dot(X(Bstar),Y(100*target),colors(2,:),20); end
        if j==7, dot(X(B),Y(Rstar),colors(2,:),23); dot(X(B),Y(R),[0 0 0],14); end
    end
end
assert(javax.imageio.ImageIO.write(im,'png',java.io.File(path)),'PNG writer unavailable.');
    function paint(rgb)
        rgb=int32(round(255*rgb)); g.setColor(java.awt.Color(rgb(1),rgb(2),rgb(3)));
    end
    function label(str,px,py,sz,bold,align,col)
        paint(col); g.setFont(java.awt.Font('SansSerif',bold,sz));
        fm=g.getFontMetrics(); g.drawString(str,int32(round(px-align*double(fm.stringWidth(str)))),int32(py));
    end
    function dot(px,py,col,diam)
        paint(col); g.fillOval(round(px-diam/2),round(py-diam/2),diam,diam);
    end
end

function imagePDF(path,files)
%% A single RGB JPEG stream on each PDF page, with byte-accurate cross references.
fid=fopen(path,'wb'); assert(fid>=0,'Cannot create the sensitivity PDF.');
release=onCleanup(@() fclose(fid)); offsets=zeros(1,8);
fprintf(fid,'%%PDF-1.4\n');
object(1); fprintf(fid,'<< /Type /Catalog /Pages 2 0 R >>\nendobj\n');
object(2); fprintf(fid,'<< /Type /Pages /Kids [3 0 R 6 0 R] /Count 2 >>\nendobj\n');
for i=1:2
    im=javax.imageio.ImageIO.read(java.io.File(files{i}));
    w=double(im.getWidth()); h=double(im.getHeight()); ph=900*h/w;
    rgb=im; model=im.getColorModel();
    if model.hasAlpha()
        rgb=java.awt.image.BufferedImage(w,h,1); g=rgb.createGraphics();
        g.setColor(java.awt.Color.WHITE); g.fillRect(0,0,w,h); g.drawImage(im,0,0,[]); g.dispose();
    end
    buf=java.io.ByteArrayOutputStream();
    assert(javax.imageio.ImageIO.write(rgb,'jpg',buf),'JPEG writer unavailable.');
    data=typecast(buf.toByteArray(),'uint8');
    n=3*i; object(n);
    fprintf(fid,['<< /Type /Page /Parent 2 0 R /MediaBox [0 0 900 %.4f] ' ...
        '/Resources << /XObject << /Im %d 0 R >> >> /Contents %d 0 R >>\nendobj\n'],ph,n+2,n+1);
    content=sprintf('q 900 0 0 %.4f 0 0 cm /Im Do Q\n',ph);
    object(n+1); fprintf(fid,'<< /Length %d >>\nstream\n%sendstream\nendobj\n',numel(content),content);
    object(n+2); fprintf(fid,['<< /Type /XObject /Subtype /Image /Width %d /Height %d ' ...
        '/ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length %d >>\nstream\n'],w,h,numel(data));
    fwrite(fid,data,'uint8'); fprintf(fid,'\nendstream\nendobj\n');
end
xref=ftell(fid); fprintf(fid,'xref\n0 9\n0000000000 65535 f \n');
fprintf(fid,'%010d 00000 n \n',offsets);
fprintf(fid,'trailer\n<< /Size 9 /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n',xref);
    function object(id)
        offsets(id)=ftell(fid); fprintf(fid,'%d 0 obj\n',id);
    end
end
