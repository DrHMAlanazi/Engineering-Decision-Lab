function [w,view]=explainWindow(o,show)
%% A snapshot of the completed study. Opening it never reads a key or sends data.
if nargin<2,show=true;end
[summary,prompt]=edl.interpret(o);
ink=[.07 .18 .26];teal=[.015 .43 .39];muted=[.24 .32 .41];
w=uifigure('Visible','off','Name','تفسير النتائج  |  Engineering Decision Lab',...
    'Position',[100 85 830 560],'Color',[.95 .97 .98]);
root=uigridlayout(w,[3 1],'RowHeight',{32,'1x',28},'Padding',[14 10 14 10]);
heading(root,['تفسير النتائج    •    ' o.action],ink,17);
tabs=uitabgroup(root);
local=uitab(tabs,'Title','الشرح المحلي');
ai=uitab(tabs,'Title','OpenRouter  |  مجاني');
copilot=uitab(tabs,'Title','MATLAB Copilot');
note=heading(root,'راجع القيم في تقرير MATLAB قبل اعتماد أي قرار.',muted,13);
g=panel(local,{30,'1x'});
heading(g,'قراءة مباشرة للحسابات  •  تعمل بلا مفتاح أو اتصال خارجي',teal,15);
brief=readout(g,summary);
g=panel(ai,{26,28,95,36,23,'1x'});
heading(g,'نماذج مجانية فقط  •  حتى 3 محاولات تلقائية بنماذج مختلفة عند تعذّر الحصول على رد كامل',teal,14);
heading(g,'عند الإرسال، يتلقى OpenRouter ومزوّدو النماذج المستخدمة الملخص نفسه. راجع الأرقام قبل مشاركتها.',ink,13);
preview=readout(g,splitLines(prompt));
tools=uigridlayout(g,[1 3],'ColumnWidth',{'1x',190,190},'Padding',[0 0 0 0]);
keyStatus=heading(tools,'المفتاح خاص بكل مستخدم.',muted,12);
editKey=control(tools,'إدخال المفتاح أو تغييره',@configureKey,ink);
send=control(tools,'إرسال وطلب التفسير',@explain,teal);
source=heading(g,'رد النموذج  •  قد يخطئ في تفسير الأرقام',muted,12);
response=readout(g,{'لم يُرسل أي طلب.'});
g=panel(copilot,{30,45,'1x',35});
heading(g,'نص جاهز لمحادثة MATLAB Copilot',teal,15);
heading(g,'انسخ النص والصقه في Copilot Chat من تبويب Home ثم أرسله. يتطلب ذلك توفر Copilot في حسابك.',ink,13);
copilotText=readout(g,splitLines(prompt));
control(g,'نسخ النص إلى الحافظة',@copyPrompt,ink);
tabs.SelectedTab=local;
view=struct('tabs',tabs,'local',local,'brief',brief,'preview',preview,...
    'response',response,'send',send,'copilotText',copilotText);
if show,w.Visible='on';end
    function copyPrompt(~,~)
        try
            clipboard('copy',prompt);
            note.Text='تم النسخ. الصق النص في Copilot Chat. يمكنك أيضًا تحديد النص ونسخه يدويًا.';
        catch
            note.Text='حدّد النص أعلاه وانسخه يدويًا إلى Copilot Chat.';
        end
    end
    function configureKey(~,~)
        %% The vault asks for a hidden value and persists it outside the project.
        if verLessThan('matlab','24.1')
            keyStatus.Text='يتطلب مربع المفتاح R2024a أو أحدث.';
            note.Text='للإصدارات الأقدم اضبط متغير البيئة OPENROUTER_API_KEY خارج المشروع.';
            return
        end
        try
            setSecret('EDL_OPENROUTER_API_KEY','Overwrite',true);
            if isvalid(w)
                keyStatus.Text='راجع مفتاحك في خزنة MATLAB.';
                if isSecret('EDL_OPENROUTER_API_KEY'),keyStatus.Text='يوجد مفتاح في خزنة MATLAB.';end
            end
        catch
            if isvalid(w),keyStatus.Text='لم يُحفظ مفتاح جديد.';end
        end
    end
    function explain(~,~)
        send.Enable='off';editKey.Enable='off';
        guard=onCleanup(@enableControls);
        try
            vault=~verLessThan('matlab','24.1');
            if ~(vault&&isSecret('EDL_OPENROUTER_API_KEY'))&&isempty(getenv('OPENROUTER_API_KEY'))
                configureKey([],[]);
                if ~isvalid(w)||~vault||~isSecret('EDL_OPENROUTER_API_KEY'),return;end
            end
        catch
            if isvalid(w),keyStatus.Text='تعذر الوصول إلى خزنة MATLAB.';end
            return
        end
        try
            [result,model,attempt]=edl.freeExplain(prompt,[],@showAttempt);
            if ~isvalid(w),return;end
            response.Value=splitLines(result);
            source.Text=sprintf('OpenRouter  •  %s  •  المحاولة %d  •  راجع الأرقام في التقرير.',model,attempt);
        catch ex
            if ~isvalid(w),return;end
            source.Text='تعذر إكمال التفسير الخارجي. الشرح المحلي متاح.';
            msg='تعذر إتمام الطلب. أعد المحاولة لاحقًا.';
            if startsWith(ex.identifier,'EDL:'),msg=ex.message;end
            response.Value={msg};
        end
    end
    function active=showAttempt(n,total,model,reason)
        active=isvalid(w);
        if ~active,return;end
        if n>1,model='نموذج مجاني بديل';end
        source.Text=sprintf('OpenRouter  •  %s  •  المحاولة %d من %d',model,n,total);
        if n==1
            msg='بانتظار التفسير. قد يستغرق الرد أكثر من دقيقة.';
        elseif strcmp(reason,'EDL:Conflict')
            msg='تعارض الرد مع نتيجة الحساب. نطلب تفسيرًا من نموذج مجاني آخر.';
        elseif strcmp(reason,'EDL:Reply')
            msg='الرد السابق فارغ أو غير مكتمل. نعيد الطلب تلقائيًا بنموذج مجاني آخر.';
        else
            msg='تعذّر إكمال الطلب السابق. نجرّب نموذجًا مجانيًا آخر تلقائيًا.';
        end
        response.Value={msg};drawnow;
        active=isvalid(w);
    end
    function enableControls()
        if isvalid(w),send.Enable='on';editKey.Enable='on';end
    end
end
function g=panel(parent,rows)
g=uigridlayout(parent,[numel(rows) 1],'RowHeight',rows,'RowSpacing',6,'Padding',[12 9 12 9]);
end
function h=heading(p,t,c,s)
h=uilabel(p,'Text',t,'FontColor',c,'FontSize',s,'Interpreter','none','WordWrap','on');
end
function h=readout(p,v)
h=uitextarea(p,'Value',v,'Editable','off','FontSize',14,'FontColor',[.07 .18 .26]);
end
function h=control(p,t,cb,c)
h=uibutton(p,'Text',t,'ButtonPushedFcn',cb,'BackgroundColor',c,'FontColor',[1 1 1],'FontSize',14);
end
function lines=splitLines(t)
lines=regexp(t,'\r\n|\n|\r','split')';
end
