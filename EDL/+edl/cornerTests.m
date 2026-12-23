function cornerTests()
%% Synthetic regression case. No catalog files, workspace variables or UI state.
names={'x','y'};lo=[0 0];hi=[Inf Inf];ops={'<=','<='};
r=edl.cornerStudy(names,[7 5],'max',[1 1;2 1],ops,[14 20],lo,hi,[8 6],[14 22]);
assert(r.feasible&&r.bounded&&r.regionBounded&&iscolumn(r.lines));
assert(isequal(r.vertices,[0 0;10 0;0 14;6 8])&&isequal(r.scores,[0;70;70;82]));
assert(isequal(r.bestPoint,[6 8])&&r.bestScore==82&&~r.planFeasible&&r.planScore==86);
s=r.alternate;
assert(isequal(s.vertices,[0 0;11 0;0 14;8 6])&&isequal(s.scores,[0;77;70;86]));
assert(isequal(s.bestPoint,[8 6])&&s.planFeasible&&s.planScore==86&&s.bestScore==86&&r.delta==4);
u=edl.cornerStudy(names(:),[7;5],'max',[1 1;2 1],ops(:),[14;20],lo(:),[NaN;NaN]);
assert(isequal(r.vertices,u.vertices)&&isequal(r.bestPoint,u.bestPoint));

%% Parallel, redundant and equality boundaries. The intersection is fractional.
r=edl.cornerStudy(names,[2;1],'min',[1 1;1 0;2 2],{'=','>=','=='},[3;0.5;6],lo,hi);
assert(size(r.vertices,1)==2&&r.bestScore==3.5&&isequal(r.bestPoint,[0.5 2.5]));
r=edl.cornerStudy(names,[1 1],'max',[1 1;2 2],ops,[3;6],lo,hi,[1 2]);
assert(size(r.vertices,1)==3&&r.bestScore==3&&r.planFeasible);
r=edl.cornerStudy(names,[1 -1],'max',[],{},[],[1 2],[4 5],[4 1]);
assert(size(r.vertices,1)==4&&r.bestScore==2&&~r.planFeasible);

%% Infeasibility, one-point region, zero rows and an unbounded improving ray.
r=edl.cornerStudy(names,[1 2],'max',[1 1],{'<='},-1,lo,hi,[0 0],0);
assert(~r.feasible&&~r.planFeasible&&isnan(r.delta)&&r.alternate.feasible);
assert(size(r.alternate.vertices,1)==1&&r.alternate.bestScore==0);
r=edl.cornerStudy(names,[1 1],'max',[0 0],{'>='},1,lo,hi,[],0);
assert(~r.feasible&&r.alternate.feasible&&~r.alternate.bounded&&r.alternate.bestScore==Inf);
r=edl.cornerStudy(names,[1 2],'min',[1 1],{'>='},1,lo,hi);
assert(r.feasible&&r.bounded&&~r.regionBounded&&r.bestScore==1);
%% Lineality can give a finite optimum with no vertices.
r=edl.cornerStudy(names,[1 0],'max',[1 0],{'<='},4,-hi,hi);
assert(r.feasible&&isempty(r.vertices)&&~r.regionBounded&&r.bounded&&r.bestScore==4);
r=edl.cornerStudy(names,[0 1],'min',[],{},[],-hi,hi);
assert(r.feasible&&~r.bounded&&r.bestScore==-Inf);
bad=false;
try
    edl.cornerStudy(names,[1 2],'max',[1 1],{'<'},1,lo,hi);
catch ex
    bad=strcmp(ex.identifier,'EDL:Corner');
end
assert(bad,'Invalid comparison accepted.');
fprintf('PASS: continuous two-variable LP vertices, plans, alternatives, infeasibility and unboundedness.\n');
end
