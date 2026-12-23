function plotRun(ax,o,k,mode)
%% Draw only measurements available for the current action.
if nargin<3||isempty(k),fields=fieldnames(o.model.metrics);k=fields{1};end
[modes,preferred]=edl.chartOptions(o);
if nargin<4,mode=preferred;end
assert(any(strcmp(modes,mode)),'This chart is unavailable for the current study.');
assert(isfield(o.model.metrics,k),'Unknown output metric.');
if isa(ax,'matlab.ui.control.Image')
    ax.UserData=chartImage(o,k,mode);
    return
end
legend(ax,'off');cla(ax,'reset');hold(ax,'on');
teal=[.02 .46 .42];blue=[.14 .32 .55];gold=[.83 .38 .08];
switch mode
    case {'Feasible region','Revised region'}
        [x,y,best,plan,label]=polygonData(o,mode);
        if numel(x)>3,fill(ax,x,y,[.82 .96 .94],'EdgeColor','none','HandleVisibility','off');end
        plot(ax,x,y,'-o','Color',teal,'LineWidth',1.8,'DisplayName','Boundary');
        plot(ax,best(1),best(2),'o','Color',blue,'MarkerFaceColor',blue,'MarkerSize',10,'DisplayName','Optimum');
        if ~isempty(plan),plot(ax,plan(1),plan(2),'x','LineWidth',2,'Color',gold,'MarkerSize',13,'DisplayName','Plan');end
        legend(ax,'show','Location','best');xlabel(ax,'x');k='y';axis(ax,'padded');
    case {'Means','Difference'}
        n=numel(o.rows);v=zeros(n,3);
        for j=1:n
            if strcmp(mode,'Difference'),v(j,:)=o.rows(j).adjusted.(k);
            else,v(j,:)=o.rows(j).intervals.(k);end
        end
        errorbar(ax,(1:n)',v(:,1),v(:,1)-v(:,2),v(:,3)-v(:,1),'o','Color',teal,'LineWidth',1.7);
        if strcmp(mode,'Difference'),yline(ax,0,'--');label='Adjusted difference vs. reference';
        else,label='Scenario means and confidence intervals';end
        xlim(ax,[.5 n+.5]);xticks(ax,1:n);xticklabels(ax,{o.rows.name});xlabel(ax,'Scenario');
    case 'Noise'
        plot(ax,[o.rows.search],'-o','Color',blue);plot(ax,[o.rows.confirmation],'-s','Color',teal);
        legend(ax,{'Search','Independent check'},'Location','best');label='Objective stability';k='Objective';xlabel(ax,'Trial');
    case 'Sensitivity'
        values=arrayfun(@(b)b.metrics.(k),o.rows);
        valid=[o.rows.feasible];u=[o.rows.input];v=values;v(~valid)=NaN;
        plot(ax,u,v,'-o','Color',teal,'LineWidth',1.6);
        plot(ax,u(~valid),values(~valid),'x','Color',gold,'MarkerSize',11);
        xlabel(ax,o.key,'Interpreter','none');label='Sensitivity   /   crosses indicate rejected points';
    case 'Value'
        bar(ax,1,o.result.metrics.(k),'FaceColor',teal);xticks(ax,1);xticklabels(ax,{'Decision'});
        label='Deterministic value';
    case 'Distribution'
        histogram(ax,o.result.run.samples.(k),'FaceColor',teal);xlabel(ax,k,'Interpreter','none');
        label='Replication distribution';k='Count';
    case 'Trace'
        z=o.result.run;f=fieldnames(z.trace(1).before);
        label='First trajectory';
        if isfield(z.trace,'step')&&any(diff([z.trace.time])>1)
            %% Do not join the saved terminal value across missing intermediate steps.
            z.trace=z.trace(1:end-1);label='First trajectory (initial steps only)';
        elseif isfield(z.trace,'clocks')&&z.trace(end).time<o.model.warmup+o.model.duration
            label='First trajectory (initial events only)';
        end
        for j=1:numel(f)
            states=arrayfun(@(a)a.after.(f{j}),z.trace);
            y=[z.trace(1).before.(f{j}) states(:)'];
            stairs(ax,[0 z.trace.time],y,'LineWidth',1.4);
        end
        legend(ax,f,'Interpreter','none','Location','best');xlabel(ax,'Time / step');k='State';
    case {'Search','Alternatives'}
        h=o.search.history;valid=[h.feasible];u=1:numel(h);
        if strcmp(mode,'Search')
            v=[h.objective];k='Objective';label='Search';xlabel(ax,'Evaluation');
        else
            v=arrayfun(@(q)q.metrics.(k),h);label=['Candidate scores / ' o.model.horizon];
            if numel(o.search.names)==1
                key=o.search.names{1};u=arrayfun(@(q)q.x.(key),h);
                xlabel(ax,key,'Interpreter','none');
            else
                xlabel(ax,'Candidate');
            end
            if strcmp(o.model.objective2,k),yline(ax,o.model.threshold,':','Target','Color',gold);end
        end
        plot(ax,u(valid),v(valid),'o','Color',teal,'MarkerSize',7,'LineWidth',1.6);
        if any(~valid)
            plot(ax,u(~valid),v(~valid),'x','Color',gold,'MarkerSize',9,'LineWidth',1.6);
            label=[label '   /   crosses indicate rejected points'];
        end
    case 'Convergence'
        r=o.result;z=r.run;v=r.convergence.(k);
        errorbar(ax,v(:,1),v(:,2),v(:,2)-v(:,3),v(:,4)-v(:,2),'-o','Color',teal,'LineWidth',1.4);
        if isfield(z.exact,k),yline(ax,z.exact.(k),'--','Exact window','Color',blue);end
        if strcmp(o.model.horizon,'window')&&strcmp(o.model.objective2,k)
            yline(ax,o.model.threshold,':','Target','Color',gold);
        end
        xlabel(ax,'Replications');label='Measurement window / pointwise intervals';
end
ylabel(ax,k,'Interpreter','none');title(ax,label,'Interpreter','none');grid(ax,'on');box(ax,'off');hold(ax,'off');
end

function img=chartImage(o,k,mode)
%% Off-screen RGB renderer for MATLAB Online. No figure, display server or GPU.
W=1320;H=460;L=153;R=W-57;T=69;B=H-83;
canvas=java.awt.image.BufferedImage(W,H,1);g=canvas.createGraphics();
guard=onCleanup(@()g.dispose()); %#ok<NASGU>
g.setRenderingHint(java.awt.RenderingHints.KEY_ANTIALIASING,java.awt.RenderingHints.VALUE_ANTIALIAS_ON);
rgb=@(hex)java.awt.Color(int32(hex2dec(hex)));
ink=rgb('122E42');grid=rgb('D8E6EF');teal=rgb('007C72');blue=rgb('215BB3');gold=rgb('C7530B');
g.setColor(rgb('FFFFFF'));g.fillRect(0,0,W,H);
g.setFont(java.awt.Font('SansSerif',0,20));
refs=[];refNames={};refColors={};names={};labels={};ci=[];edges=[];ok=[];connect=false;
colors={teal,blue,rgb('843DC7'),rgb('C63969'),rgb('2D8512'),gold};
switch mode
    case {'Feasible region','Revised region'}
        [x,y,best,plan,title]=polygonData(o,mode);k='y';xl='x';
        names={'Boundary','Optimum'};colors={teal,blue,gold};
        if ~isempty(plan),names{end+1}='Plan';end
    case {'Means','Difference'}
        x=1:numel(o.rows);labels={o.rows.name};xl='Scenario';field='intervals';title='Scenario means and confidence intervals';
        if strcmp(mode,'Difference')
            title='Adjusted difference vs. reference';field='adjusted';refs=0;refColors={blue};refNames={'Reference'};
        end
        a=zeros(3,numel(x));for i=x,a(:,i)=reshape(o.rows(i).(field).(k),3,1);end
        y=a(1,:);ci=a(2:3,:);
    case 'Noise'
        title='Objective stability';xl='Trial';k='Objective';x=1:numel(o.rows);
        y=[[o.rows.search];[o.rows.confirmation]];names={'Search','Independent check'};colors={blue,teal};connect=true;
    case 'Sensitivity'
        title='Sensitivity';xl=o.key;x=[o.rows.input];ok=[o.rows.feasible];connect=true;
        y=arrayfun(@(a)a.metrics.(k),o.rows);
    case 'Value'
        title='Deterministic value';xl='Decision';x=1;edges=[.7 1.3];y=o.result.metrics.(k);labels={sprintf('%.8g',y)};
    case 'Distribution'
        title='Replication distribution';xl=k;[y,edges]=histcounts(o.result.run.samples.(k));
        x=edges(1:end-1)+diff(edges)/2;k='Count';
    case 'Trace'
        title='First trajectory';xl='Time / step';k='State';tr=o.result.run.trace;names=fieldnames(tr(1).before);
        if isfield(tr,'step')&&any(diff([tr.time])>1)
            tr=tr(1:end-1);title='First trajectory (initial steps only)';
        elseif isfield(tr,'clocks')&&tr(end).time<o.model.warmup+o.model.duration
            title='First trajectory (initial events only)';
        end
        x=[0 tr.time];y=zeros(numel(names),numel(x));
        for i=1:numel(names)
            key=names{i};a=arrayfun(@(b)b.after.(key),tr);y(i,:)=[tr(1).before.(key) a(:)'];
        end
    case {'Search','Alternatives'}
        h=o.search.history;x=1:numel(h);ok=[h.feasible];
        if strcmp(mode,'Search')
            title='Search';xl='Evaluation';k='Objective';y=[h.objective];
        else
            title=['Candidate scores / ' o.model.horizon];xl='Candidate';y=arrayfun(@(a)a.metrics.(k),h);
            if numel(o.search.names)==1,xl=o.search.names{1};x=arrayfun(@(a)a.x.(xl),h);end
        end
    case 'Convergence'
        title='Measurement window / pointwise intervals';xl='Replications';a=o.result.convergence.(k)';
        x=a(1,:);y=a(2,:);ci=a(3:4,:);connect=true;
        if isfield(o.result.run.exact,k),refs=o.result.run.exact.(k);refNames={'Exact window'};refColors={blue};end
end
if (strcmp(mode,'Alternatives')||(strcmp(mode,'Convergence')&&strcmp(o.model.horizon,'window')))&&strcmp(o.model.objective2,k)
    refs(end+1)=o.model.threshold;refNames{end+1}='Target';refColors{end+1}=gold;
end
if isempty(ok),ok=true(1,numel(x));end
if any(~ok),names={'o  Feasible','x  Rejected'};colors={teal,gold};end
%% Use the full extents, including error limits, targets and bar baselines.
extents=[y(:);ci(:);refs(:)];if ~isempty(edges),extents(end+1)=0;end
region=any(strcmp(mode,{'Feasible region','Revised region'}));extra=[];
if region&&~isempty(plan),extra=plan(1);extents(end+1)=plan(2);end
[xb,xt]=chartScale([x(:);edges(:);extra],7);[yb,yt]=chartScale(extents,5);
if ~isempty(labels),xb=[.5 numel(x)+.5];xt=x;end
if numel(labels)>8,labels={};xt=unique(round(linspace(1,numel(x),8)));xl='Scenario index';end
px=@(z)round(L+(R-L)*(z-xb(1))/diff(xb));py=@(z)round(B-(B-T)*(z-yb(1))/diff(yb));
g.setColor(ink);g.setFont(java.awt.Font('SansSerif',1,26));chartText(g,title,21,39,0);
g.setFont(java.awt.Font('SansSerif',0,20));fm=g.getFontMetrics();pos=R;
keys=[names(:)' refNames];palette=[colors(1+mod(0:numel(names)-1,numel(colors))) refColors];
for i=numel(keys):-1:1
    w=double(fm.stringWidth(keys{i}));if pos-w<610,break;end
    g.setColor(palette{i});chartText(g,keys{i},pos,39,1);pos=pos-w-38;
end
g.setColor(ink);chartText(g,xl,(L+R)/2,H-12,.5);
g.rotate(-pi/2);chartText(g,k,-(B+T)/2,31,.5);g.rotate(pi/2);
for i=1:numel(xt)
    u=px(xt(i));g.setColor(grid);g.drawLine(u,T,u,B);g.setColor(ink);s=sprintf('%.6g',xt(i));
    if ~isempty(labels),s=labels{i};if fm.stringWidth(s)>(R-L)/numel(labels)-6,s=sprintf('#%d',i);end,end
    chartText(g,s,u,B+32,.5);
end
for t=yt
    v=py(t);g.setColor(grid);g.drawLine(L,v,R,v);g.setColor(ink);chartText(g,sprintf('%.6g',t),L-12,v+7,1);
end
g.setStroke(java.awt.BasicStroke(single(2.5)));
for i=1:numel(refs)
    g.setColor(refColors{i});v=py(refs(i));d=13;if strcmp(refNames{i},'Target'),d=4;end
    for u=L:d+8:R,g.drawLine(u,v,min(R,u+d),v);end
end
%% Preserve the sequence of observations and break lines at rejected inputs.
X=px(x);Y=py(y);
if region
    if numel(X)>3
        g.setColor(rgb('D3F0EA'));g.fillPolygon(int32(X),int32(Y),numel(X));
    end
    g.setColor(teal);g.drawPolyline(int32(X),int32(Y),numel(X));
    for i=1:numel(X)-1,g.fillOval(X(i)-5,Y(i)-5,10,10);end
    u=px(best(1));v=py(best(2));g.setColor(blue);g.fillOval(u-10,v-10,20,20);
    if ~isempty(plan)
        u=px(plan(1));v=py(plan(2));g.setColor(gold);g.setStroke(java.awt.BasicStroke(single(4)));
        g.drawLine(u-12,v-12,u+12,v+12);g.drawLine(u-12,v+12,u+12,v-12);
    end
elseif ~isempty(edges)
    g.setColor(teal);base=py(0);e=px(edges);
    for i=find(y~=0),g.fillRect(e(i),min(base,Y(i)),max(1,e(i+1)-e(i)-2),max(1,abs(base-Y(i))));end
    g.setColor(ink);g.drawLine(L,base,R,base);
elseif strcmp(mode,'Trace')
    u=repelem(X,2);
    for j=1:size(y,1)
        v=repelem(Y(j,:),2);g.setColor(colors{1+mod(j-1,numel(colors))});
        g.drawPolyline(int32(u(2:end)),int32(v(1:end-1)),numel(u)-1);
    end
else
    for j=1:size(y,1)
        c=colors{j};g.setColor(c);V=Y(j,:);
        if connect
            for i=find(ok(1:end-1)&ok(2:end)),g.drawLine(X(i),V(i),X(i+1),V(i+1));end
        end
        ids=1:numel(X);
        if ~connect&&numel(ids)>2000,[~,ids]=unique([X(:) V(:) ok(:)],'rows');ids=ids(:)';end
        for i=ids
            u=X(i);v=V(i);g.setColor(c);
            if ~isempty(ci)
                p=py(ci(1,i));q=py(ci(2,i));g.drawLine(u,p,u,q);g.drawLine(u-8,p,u+8,p);g.drawLine(u-8,q,u+8,q);
            end
            if ~ok(i)
                g.setColor(gold);g.drawLine(u-6,v-6,u+6,v+6);g.drawLine(u-6,v+6,u+6,v-6);
            elseif j==2
                g.drawRect(u-5,v-5,10,10);
            else
                g.drawOval(u-6,v-6,12,12);
            end
        end
    end
end
%% TYPE_INT_RGB packs each pixel as 0x00RRGGBB in row-major order.
buf=canvas.getRaster().getDataBuffer();raw=typecast(int32(buf.getData()),'uint8');
pixels=reshape(raw,4,W,H);[~,~,order]=computer;channels=[3 2 1];if order=='B',channels=[2 3 4];end
img=permute(pixels(channels,:,:),[3 2 1]);
end

function [bounds,ticks]=chartScale(z,n)
lo=min(z);hi=max(z);gap=hi-lo;
if gap==0,gap=max(1,abs(lo)*.1);lo=lo-gap/2;hi=hi+gap/2;end
bounds=[lo-.06*gap hi+.06*gap];unit=10^floor(log10(gap/n));
steps=unit*[1 2 2.5 5 10];step=steps(find(steps>=gap/n,1));
if all(z==fix(z)),step=max(1,ceil(step));end
ticks=(ceil(lo/step):floor(hi/step))*step;
end

function chartText(g,s,x,y,alignment)
fm=g.getFontMetrics();x=x-alignment*double(fm.stringWidth(s));
g.drawString(char(s),int32(round(x)),int32(round(y)));
end

function [x,y,best,plan,label]=polygonData(o,mode)
%% Sort the verified vertices around their centroid for the convex boundary.
q=o.corners;if strcmp(mode,'Revised region'),q=q.alternate;end
v=q.vertices;d=v-mean(v,1);[~,idx]=sort(atan2(d(:,2),d(:,1)));
idx=[idx;idx(1)];x=v(idx,1).';y=v(idx,2).';best=q.bestPoint;plan=o.model.labStudy.plan;
label=sprintf('%s   /   Z = %.7g',mode,q.bestScore);
if ~isempty(plan)
    if q.planFeasible,label=[label '   /   plan feasible'];else,label=[label '   /   plan rejected'];end
end
end
