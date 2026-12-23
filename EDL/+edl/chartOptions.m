function [modes,preferred]=chartOptions(o,action)
%% Only expose plots for which the completed run actually contains data.
if nargin<2,action=o.action;end
switch o.action
    case 'compare'
        modes={'Means'};
        if numel(o.rows)>1,modes={'Difference','Means'};end
    case 'noise'
        modes={'Noise'};
    case 'sweep'
        modes={'Sensitivity'};
    otherwise
        r=o.result;
        if r.run.n>1,modes={'Convergence','Distribution'};else,modes={'Value'};end
        if ~isempty(r.run.trace),modes{end+1}='Trace';end
        if isfield(o.search,'history')&&~isempty(o.search.history)
            modes=[modes {'Alternatives','Search'}];
        end
end
preferred=modes{1};
if strcmp(action,'trace')&&any(strcmp(modes,'Trace'))
    preferred='Trace';
elseif strcmp(action,'optimize')&&any(strcmp(modes,'Alternatives'))&&...
        (~isempty(o.model.events)||o.result.run.n==1||strcmp(o.model.horizon,'steady'))
    preferred='Alternatives';
end
if isfield(o,'corners')&&o.corners.regionBounded&&~isempty(o.corners.vertices)
    preferred='Feasible region';modes=[{preferred} modes];
    other=o.corners.alternate;
    if ~isempty(other)&&other.regionBounded&&~isempty(other.vertices)
        modes{end+1}='Revised region';
    end
end
end
