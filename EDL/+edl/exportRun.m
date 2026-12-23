function folder=exportRun(o,parent,fig)
%% Retain exact inputs, decisions, uncertainty, clocks, raw observations and provenance.
if nargin<2,parent=pwd;end
assert(isfolder(parent),'Choose a writable parent directory.');
[~,id]=fileparts(tempname(parent));
destination=fullfile(parent,['EDL_' datestr(now,'yyyymmdd_HHMMSS') '_' id]);
%% Publish only a complete export. A failed plot or write leaves no partial report.
folder=tempname(parent);
[ok,msg]=mkdir(folder);assert(ok&&isempty(msg),'Cannot create export directory: %s',msg);
cleanup=onCleanup(@()removeTemporary(folder));
if isfield(o.model,'callback')&&isa(o.model.callback,'function_handle')
    o.model.callback=func2str(o.model.callback);
end
[textModel,jsonModel]=edl.encode(o.model);
edl.writeText(fullfile(folder,'model.json'),textModel);
save(fullfile(folder,'result.mat'),'o','-v7');
jsonResult=o;jsonResult.model=jsonModel;
edl.writeText(fullfile(folder,'result.json'),jsonencode(jsonResult));
if isfield(o,'result')
    z=o.result.run;fn=fieldnames(z.samples);V=zeros(z.n,numel(fn));
    for i=1:numel(fn),V(:,i)=z.samples.(fn{i});end
    csvFile(fullfile(folder,'samples.csv'),fn,V);
    if strcmp(o.action,'optimize')
        h=o.search.history; names=o.search.names;v=zeros(numel(h),numel(names)+3);
        for i=1:numel(h)
            for j=1:numel(names),v(i,j)=h(i).x.(names{j});end
            v(i,end-2:end)=[h(i).objective h(i).feasible h(i).violation];
        end
        labels={'objective_value','is_feasible','violation_sum'};
        csvFile(fullfile(folder,'search.csv'),[decisionLabels(names,labels) labels],v);
    end
elseif strcmp(o.action,'compare')
    fn=fieldnames(o.model.metrics); decisions=fieldnames(o.model.variables); constants=fieldnames(o.model.constants);
    labels={'index','seed','mean','lo','hi','delta','deltaLo','deltaHi','adjustedDelta','adjustedLo','adjustedHi',...
        'duration','warmup','steps'};
    for i=1:numel(decisions),labels{end+1}=['x_' decisions{i}];end
    for i=1:numel(constants),labels{end+1}=['constant_' constants{i}];end
    for j=1:numel(fn)
        k=fn{j};v=zeros(numel(o.rows),numel(labels));
        for i=1:numel(o.rows)
            b=o.rows(i);v(i,1:14)=[i b.seed b.intervals.(k) b.difference.(k) b.adjusted.(k) b.duration b.warmup b.steps];
            for h=1:numel(decisions),v(i,14+h)=b.x.(decisions{h});end
            for h=1:numel(constants),v(i,14+numel(decisions)+h)=b.constants.(constants{h});end
        end
        name=['compare_' k '.csv'];
        if sum(strcmpi(k,fn))>1,name=sprintf('compare_%d_%s.csv',j,k);end
        csvFile(fullfile(folder,name),labels,v);
    end
else
    fn=fieldnames(o.model.variables);
    metrics={};
    if strcmp(o.action,'noise')
        labels={'seed','runs','budget','search','confirmation','feasible','evaluations','seconds','checkSeed','analytic'};
    else
        labels={'input','objective','feasible','certified','seed','runs'};
        metrics=fieldnames(o.model.metrics);
    end
    metricLabels=cell(1,numel(metrics));
    for j=1:numel(metrics),metricLabels{j}=['metric_' metrics{j}];end
    v=zeros(numel(o.rows),numel(labels)+numel(fn)+numel(metrics));
    for i=1:numel(o.rows)
        for j=1:numel(labels),v(i,j)=o.rows(i).(labels{j});end
        for j=1:numel(fn),v(i,numel(labels)+j)=o.rows(i).x.(fn{j});end
        for j=1:numel(metrics),v(i,numel(labels)+numel(fn)+j)=o.rows(i).metrics.(metrics{j});end
    end
    csvFile(fullfile(folder,[o.action '.csv']),[labels decisionLabels(fn,[labels metricLabels]) metricLabels],v);
end
img='';
if nargin>2&&~isempty(fig)
    picture=fullfile(folder,'chart.png');
    if isa(fig,'matlab.ui.control.Image')
        pixels=fig.UserData;
        assert(isa(pixels,'uint8') && ndims(pixels)==3 && size(pixels,3)==3,'The chart has not been rendered.');
        imwrite(pixels,picture,'png');
    else
        exportgraphics(fig,picture,'Resolution',180);
    end
    check=imread(picture);
    assert(~isempty(check)&&max(check(:))>min(check(:)),'The exported chart is blank.');
    img='<img src="chart.png" alt="Study plot">';
end
a=edl.report(o);
html=['<!doctype html><html lang="ar" dir="rtl"><meta charset="utf-8"><title>Engineering Decision Lab</title>' ...
    '<style>body{margin:36px auto;max-width:900px;color:#152f45;padding:0 25px;font:16px/1.7 Arial,sans-serif}' ...
    'header{background:#102f43;color:white;padding:17px 24px;border-radius:10px;letter-spacing:2px}' ...
    'h2{color:#08685e;border-bottom:2px solid #a1d9cd;padding-bottom:6px;break-after:avoid;font-size:21px}' ...
    'p{margin:6px 0;overflow-wrap:anywhere;white-space:pre-wrap}p[dir=ltr]{font:14px/1.55 monospace;background:#f2f6f7;padding:8px;border-left:3px solid #168475}' ...
    'img{max-width:100%;}@media print{body{margin:0}p{break-inside:avoid}}</style><body>' ...
    '<header dir="ltr">EDL &nbsp; / &nbsp; ENGINEERING DECISION LAB</header>'];
for j=1:numel(a)
    s=char(a{j});s=strrep(strrep(strrep(s,'&','&amp;'),'<','&lt;'),'>','&gt;');
    if startsWith(s,'# ')
        line=['<h2>' s(3:end) '</h2>'];
    elseif ~isempty(regexp(s,'^[A-Za-z0-9{|(]','once'))
        line=['<p dir=ltr>' s '</p>'];
    else
        line=['<p>' s '</p>'];
    end
    html=[html line newline];
    if j==2,html=[html img];end
end
edl.writeText(fullfile(folder,'report.html'),[html '</body></html>']);
assert(~isfolder(destination)&&~isfile(destination),'Export destination already exists.');
[ok,msg]=movefile(folder,destination); assert(ok,'Cannot finalize export: %s',msg);
folder=destination;
end
function removeTemporary(path)
if isfolder(path),rmdir(path,'s');end
end
function names=decisionLabels(names,labels)
%% Avoid duplicate CSV headers when a decision is named seed, objective, etc.
names=names(:)';
for i=1:numel(names)
    while any(strcmp(names{i},[labels names(1:i-1)])),names{i}=['x_' names{i}];end
end
end
function csvFile(path,labels,v)
fid=fopen(path,'w');assert(fid>=0,'Cannot write CSV.');
fmt=[repmat('%.17g,',1,size(v,2)-1) '%.17g\n'];
try
    fprintf(fid,'%s\n',strjoin(labels,','));
    fprintf(fid,fmt,v');
    [msg,code]=ferror(fid);
    assert(code==0,'Cannot write CSV: %s',msg);
catch ex
    fclose(fid);rethrow(ex);
end
assert(fclose(fid)==0,'Cannot finish writing CSV.');
end
