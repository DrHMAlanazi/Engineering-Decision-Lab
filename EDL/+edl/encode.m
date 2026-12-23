function [s,m]=encode(m)
%% Return JSON and the equivalent object for GUI fields and nested result files.
if isfield(m,'callback')&&isa(m.callback,'function_handle'),m.callback=func2str(m.callback);end
for f={'events','scenarios'}
    k=f{1};
    if isfield(m,k)&&isstruct(m.(k))&&isscalar(m.(k)),m.(k)={m.(k)};end
end
%% JSON encoders can flatten a 2-D cell array in column-major order.
%% Use a vector of rows, including for one-state matrices. Preserve nested rows.
if isfield(m,'matrix') && ~isempty(m.matrix)
    P=m.matrix;
    if isnumeric(P)&&isscalar(P)
        m.matrix={{P}};
    elseif iscell(P) && ~(isvector(P)&&all(cellfun(@(r)iscell(r)||(isnumeric(r)&&~isscalar(r)),P)))
        m.matrix=cell(size(P,1),1);
        for i=1:size(P,1),m.matrix{i}=P(i,:);end
    end
end
if exist('OCTAVE_VERSION','builtin'),s=jsonencode(m);else,s=jsonencode(m,'PrettyPrint',true);end
end
