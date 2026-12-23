function writeText(path,content)
%% Write UTF-8 independently of system locale.
if isstring(content)&&isscalar(content)&&~ismissing(content),content=char(content);end
assert(ischar(content)&&(isrow(content)||isempty(content)),'Expected one text value.');
b=unicode2native(content,'UTF-8');
fid=fopen(path,'wb');assert(fid>=0,'Cannot open file for writing.');
try
    assert(fwrite(fid,b,'uint8')==numel(b),'Incomplete write.');
catch ex
    fclose(fid);rethrow(ex);
end
assert(fclose(fid)==0,'Cannot finish writing the file.');
end
