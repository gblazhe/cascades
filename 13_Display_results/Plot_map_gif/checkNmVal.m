function C = checkNmVal(C)
% checkNmVal checks if the cell array C contains name-value pairs, and deletes all non-compliant entries
% Useful for functions with name-value pair inputs -> C = varargin

%% (1) Class and number of element checks

if ~iscell(C)
    warning('%s is no cell array', inputname(1));
    C = {};
    return
elseif rem(numel(C),2) ~= 0
    warning('%s has %i elements, but with name-value pairs there should be an even number. Last argument is deleted', inputname(1),...
        numel(C));
    C(end) = [];
    return
end


%% (2) Check each name-value pair individually

bOk = true(1,numel(C)/2); % Boolean indicating that the name-value pairs are ok

for iC = 1:numel(bOk)
    if ~ischar(C{2*iC-1}) % Name must be a character array
        bOk(iC) = false;
    end
end

if ~all(bOk)
    warning('Name-value pairs %s in %s are invalid (e.g. wrong class of the name).', num2str(find(~bOk)),...
        inputname(1))
    C(repelem(~bOk,1,2)) = [];
end
end
