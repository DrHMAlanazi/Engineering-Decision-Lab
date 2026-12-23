function varargout=EngineeringDecisionLab(varargin)
%% Run EngineeringDecisionLab to open the desktop lab, or call it without graphics.
%% o = EngineeringDecisionLab(1,'optimize');
%% m = edl.model(2); m.constants.load = 500; o = EngineeringDecisionLab(m);
%% o = EngineeringDecisionLab('myModel.json','compare');
if nargin==0
    out=edl.app();
else
    out=edl.solve(varargin{:});
end
if nargout>0,varargout{1}=out;
elseif nargin>0,disp(strjoin(edl.report(out),newline));end
end
