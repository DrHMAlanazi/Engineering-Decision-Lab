function g=gallery(parent,names,open,begin,importStudy,resume)
%% Course landing page. No study is preloaded or run.
night=[9 24 33]/255;paper=[17 41 52]/255;card=[23 55 69]/255;
mint=[165 240 222]/255;soft=[187 208 217]/255;white=[1 1 1];
pane=uipanel(parent,'BorderType','none','Units','normalized','Position',[0 0 1 1],'BackgroundColor',night);
outer=grid(pane,{'1x'},{40,120,32,'1x',24},night,[24 13 24 12]);
bar=grid(outer,{125,105,120,'1x',230},{'1x'},night,[0 0 0 0]);
cmd(bar,'استيراد نموذج',importStudy,card,white,13);
again=cmd(bar,'متابعة',resume,card,mint,13);again.Enable='off';
cmd(bar,'دليل المراحل',@guide,card,white,13);
txt(bar,'EE703    /    ENGINEERING DECISION LAB',13,soft,'center');
txt(bar,'مختبر القرار الهندسي',21,white,'right');
hero=grid(outer,{200,'1x'},{22,36,22},paper,[22 10 24 10]);
create=cmd(hero,'إنشاء جديد',@newScreen,mint,night,18);
create.Layout.Row=[1 3];create.Layout.Column=1;
place(txt(hero,'النمذجة والمحاكاة والأمثلية',14,mint,'right'),1,2);
headline=place(txt(hero,'من النموذج إلى القرار',26,white,'right'),2,2);
sub=place(txt(hero,'ابدأ بمسألتك أو افتح أحد النماذج أدناه لتعدّل بياناته وتختبر قرارك.',14,soft,'right'),3,2);
strip=grid(outer,{180,'1x'},{'1x'},night,[0 0 0 0]);
count=txt(strip,sprintf('%02d    /    MODELS',numel(names)),13,mint,'left');
section=txt(strip,'استكشف النماذج الجاهزة',18,white,'right');
deck=grid(outer,{'1x'},{'1x'},night,[0 0 0 0]);
cards=layer(deck,night);
tiles=grid(cards,{'1x','1x','1x'},repmat({'1x'},1,ceil(numel(names)/3)),night,[0 0 0 0]);
buttons=cell(size(names));
for k=1:numel(names)
    title=regexprep(names{k},'^\s*\d+\s+','');
    title=strrep(title,'مقارنة الشحن السلكي · ','الشحن السلكي  ·  ');
    block=grid(tiles,{'1x',38},{'1x'},paper,[4 4 9 4]);
    place(block,ceil(k/3),3-mod(k-1,3));
    buttons{k}=cmd(block,title,@(~,~)open(k),card,white,13);
    buttons{k}.Tooltip=names{k};
    cmd(block,sprintf('%02d',k),@(~,~)open(k),paper,mint,14);
end
paths=layer(deck,night);paths.Visible='off';deck.RowHeight={'1x'};deck.ColumnWidth={'1x'};
options=grid(paths,{'1x','1x'},{'1x'},night,[0 16 0 16]);
general=choice('02   /   MODELING','دراسة هندسية عامة',...
    {'عرّف متغيرات القرار والثوابت ومقاييس الأداء.',...
     'اختر معادلات مباشرة أو محاكاة أو حالات وانتقالات.',...
     'راجع الصياغة ثم افتح الدراسة للتجارب والتحليل.'},'إنشاء دراسة عامة','course');
linear=choice('01   /   LINEAR PROGRAMMING','برمجة خطية بمتغيّرين',...
    {'أدخل أوقاتًا أو كميات مستمرة وحدود الموارد.',...
     'حدّد الهدف والقيود واحسب النقاط الركنية وقيمها.',...
     'اختبر خطة مقترحة ثم غيّر حدود الموارد وقارن.'},'إنشاء مسألة خطية','linear');
txt(outer,'جامعة الملك عبدالعزيز     •     الهندسة الكهربائية وهندسة الحاسبات     •     EE703',12,soft,'center');
g=struct('panel',pane,'resume',again,'new',create,'linear',linear,'general',general,...
    'cards',{buttons},'start',@newScreen,'home',@homeScreen,'choices',paths);
    function c=choice(code,name,steps,action,kind)
        p=grid(options,{'1x'},{26,43,'1x','1x','1x',48},paper,[20 20 20 20]);
        txt(p,code,13,mint,'right');txt(p,name,21,white,'right');
        for n=1:3
            item=txt(p,steps{n},15,soft,'right');item.WordWrap='on';
        end
        c=cmd(p,action,@(~,~)begin(kind),mint,night,16);
    end
    function newScreen(varargin)
        cards.Visible='off';paths.Visible='on';create.Text='العودة للنماذج';create.ButtonPushedFcn=@homeScreen;
        headline.Text='ما نوع المسألة التي تريد حلها؟';
        sub.Text='اختر المسار المناسب. ستبدأ ببياناتك وتنتقل بين الخطوات حتى مراجعة النتيجة.';
        section.Text='اختر مسار الدراسة';count.Text='02    /    PATHS';
    end
    function homeScreen(varargin)
        paths.Visible='off';cards.Visible='on';create.Text='إنشاء جديد';create.ButtonPushedFcn=@newScreen;
        headline.Text='من النموذج إلى القرار';
        sub.Text='ابدأ بمسألتك أو افتح أحد النماذج أدناه لتعدّل بياناته وتختبر قرارك.';
        section.Text='استكشف النماذج الجاهزة';count.Text=sprintf('%02d    /    MODELS',numel(names));
    end
    function guide(~,~)
        uialert(ancestor(pane,'figure'),strjoin({'١   عرّف القرار والمتغيرات والوحدات والحدود.',...
            '٢   اكتب العلاقة الرياضية واختر إن كانت المحاكاة ضرورية.',...
            '٣   اختبر حالة يمكن التحقق منها يدويًا.',...
            '٤   قارن البدائل مع تثبيت بقية الفرضيات.',...
            '٥   راجع المقاييس والرسوم ودرجة عدم اليقين.',...
            '٦   حدّد هدفك والقيود وابحث عن قرار مستوفٍ.',...
            '٧   افحص النتيجة وغيّر أحد الحدود للتحقق من حساسيتها.'},newline),...
            'دليل مراحل المقرر','Icon','info');
    end
end
function h=layer(parent,bg)
h=uipanel(parent,'BorderType','none','BackgroundColor',bg);
h.Layout.Row=1;h.Layout.Column=1;
end
function p=grid(parent,cols,rows,bg,pad)
p=uigridlayout(parent,[numel(rows) numel(cols)],'ColumnWidth',cols,'RowHeight',rows,...
    'Padding',pad,'ColumnSpacing',10,'RowSpacing',8,'BackgroundColor',bg);
end
function h=place(h,row,col)
h.Layout.Row=row;h.Layout.Column=col;
end
function h=txt(p,t,sz,c,align)
h=uilabel(p,'Text',t,'FontSize',sz,'FontWeight','bold','FontColor',c,'Interpreter','none','HorizontalAlignment',align);
end
function h=cmd(p,t,cb,bg,fg,sz)
h=uibutton(p,'Text',t,'ButtonPushedFcn',cb,'BackgroundColor',bg,'FontColor',fg,'FontSize',sz,'FontWeight','bold');
end
