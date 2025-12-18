function varargout = parseVarargin(Vararg, ArgSpec, bWarnDefault, bKeepStructNm)
% parseVarargin parses name-value pairs given to a function, or fields in a scalar struct
%
%% INPUTS
% Vararg    varargin argument from a function, OR scalar struct where the fields in ArgSpec(:,1) should be
%           defined
% ArgSpec   nArgs x 3 or 4 cell array with the following columns:
% ArgSpec(i,1)  Name of expected argument i (Case insensitive for cell arrays, case sensitive for structs)
% ArgSpec(i,2)  Allowable class(es) of argument i, e.g. {'char', 'cellstr','numeric'}.
% ArgSpec(i,3)  Default value if the argument was not found or invalid
% ArgSpec(i,4)  Expected size (as vector) or number of elements (scalar). Negative scalar = at least as many
%               elements
% bWarnDefault [1 x 1] boolean indicating that a warning should be issued if the default option (ArgSpec(i,3)
%            is used. Default: False
% 
%% OUTPUTS
% Found/Default input arguments in the same order as in ArgSpec

%% HISTORY
% 27-Feb-19, RWu: Introduced checkNmVal
% 19-Feb-19, RWu: Introduced bKeepStructNm
% 28-Nov-18, RWu: Speed up by searching subfields only once for struct input, and only searching subfields
% if required
% 13-Aug-18, RWu: Enabled negative ArgSpec(i,4)
% 24-Jul-18, RWu: Made check for field existence case-insensitive
% 23-May-18, RWu: Added isequalIgnNan
% 17-Apr-18, RWu: Added bWarnDefault
% 01-Dec-17, RWu: Also allowed empty matrices for size check
% 27-Nov-17, RWu: Extended functionality to treat struct in Vararg
% 24-Oct-17, RWu: Added size expectation
% 19-Oct-17, RWu: Created

%% (1) Initialisation

if nargout ~= size(ArgSpec,1)
    error('Number of output arguments ~= Number of expected values in Vararg')
elseif ~any( size(ArgSpec,2) == [3,4])
    error('ArgSpec is expected to have 3 or 4 columns')
end

if nargin < 3 || isempty(bWarnDefault)
    bWarnDefault = false;
end
if nargin < 4 || isempty(bKeepStructNm)
    bKeepStructNm = false;
end

%% (2) Basic checks on Vararg

% (2a) If Vararg is a cell array of name-value pairs
if iscell(Vararg)
    Vararg = checkNmVal(Vararg); 
elseif isstruct(Vararg) && numel(Vararg) == 1 % (2b) Scalar struct
    
else
    error('Vararg (class %s, size [%s]) has not been enabled', class(Vararg), num2str(size(Vararg)))
end

%% (3) Find expected elements in ArgSpec

if iscell(Vararg)
    nArg = numel(Vararg)/2;
    bVarargUsed = false(nArg, 1); % Boolean indicating that this argument has been parsed
    Vararg = reshape(Vararg, [2, nArg]); % Reshape Vararg to 2 rows. 1st row with names, 2nd with values
elseif isstruct(Vararg)
    % Struct input -> Get field names
    % Check if there are any substructure references (dots) in ArgSpec{iSpec,1} and count them
    nDots = cellfun(@numel, regexp(ArgSpec(:,1),'\.'));
    FldNames = subfieldnames(Vararg, bKeepStructNm, max(nDots)+1);
end

for iSpec = 1:size(ArgSpec,1)
    
    % (3.1) Find the data corresponding to ArgSpec{iSpec,1} in Vararg
    if isstruct(Vararg) % (3.1 a)Case struct
        [bIsfld, ArgSpec{iSpec,1}] = issubfieldCaseIns(FldNames, ArgSpec{iSpec,1}); % Case-insensitive check for subfields
        if  ~bIsfld
            varargout{iSpec} = ArgSpec{iSpec,3}; % Not found -> Use default
            if bWarnDefault
                warning('Default value %s is used for parameter %s', val2str(ArgSpec{iSpec,3}), ArgSpec{iSpec,1})
            end
            continue
        else
            curData = getFieldInStructArray(Vararg, ArgSpec{iSpec,1}, false);
            curArgName = ArgSpec{iSpec,1}; % Extract name of the current argument (only makes sense for different cases if Vararg is a cell)
        end
    else % (3.1 b) Case cell array
        icurArg = strcmpi(ArgSpec{iSpec,1}, Vararg(1,:));
        if ~any(icurArg)
            varargout{iSpec} = ArgSpec{iSpec,3}; % Not found -> Use default
            if bWarnDefault
                warning('Default value %s is used for parameter %s', val2str(ArgSpec{iSpec,3}), ArgSpec{iSpec,1})
            end
            continue
        elseif sum(icurArg) > 1
            % More than 1 match -> Use first
            warning('Several name-value pairs [%i] have the same name. 1st instance is taken')
            icurArg = find(icurArg);
            icurArg = icurArg(1);
        end
        bVarargUsed(icurArg) = true;
        curData = Vararg{2, icurArg};
        curArgName = Vararg{1,icurArg};
    end
    
    % (3.2) Check class
    bOk = checkClass(curData, ArgSpec{iSpec,2});
    if bOk
        varargout{iSpec} = curData;
    else
        warning('Input argument "%s" has an unexpected class (%s). Default %s is used',...
            curArgName, class(curData), val2str(ArgSpec{iSpec,3}))
        varargout{iSpec} = ArgSpec{iSpec,3}; % Wrong class -> Use default
        continue
    end
    
    % (3.3) Check size
    if size(ArgSpec,2) > 3 && ~isempty(ArgSpec{iSpec,4})
        bMinNumel = false; % Boolean indicating that a minimum number of elements is given
        if numel(ArgSpec{iSpec,4}) == 1 % Scalar size -> Check number of elements
            if ArgSpec{iSpec,4} >= 0
                szChkFun = @(a) numel(a) == ArgSpec{iSpec,4};
            else
                bMinNumel = true;
                szChkFun = @(a) numel(a) >= abs(ArgSpec{iSpec,4});
            end
        else
            szChkFun = @(a) isequalIgnNan(size(a), ArgSpec{iSpec,4});
        end
        
        if ~szChkFun(curData) && ~isempty(curData)
            warning('Input argument "%s" (size [%s]) was expected to have size/numel [%s]. Default %s is used',...
                curArgName, num2strShort(size(curData)), num2strShort(ArgSpec{iSpec,4}), val2str(ArgSpec{iSpec,3}))
            varargout{iSpec} = ArgSpec{iSpec,3}; % Wrong size -> Use default
        elseif ~szChkFun(curData) && bMinNumel
            varargout{iSpec} = ArgSpec{iSpec,3}; % Does not fulfill minimum number of elements -> Use default
            if ~isempty(curData) % Issue warning if there was a wrong number of elements
            warning('Input argument "%s" (size [%s]) was expected to have at least %i elements. Default %s is used',...
                curArgName, num2strShort(size(curData)), num2strShort(-ArgSpec{iSpec,4}), val2str(ArgSpec{iSpec,3}))
            end
        end
    end
end

%% (4) Postprocessing

if iscell(Vararg) && any(~bVarargUsed)
    warning('Input argument(s) "%s" have not been used.', strjoin(Vararg(1,~bVarargUsed),'", "'))
end

end

function bEq = isequalIgnNan(a, b)
% checks if a and b are equal, ignoring NaN values, e.g. [nan, 1] and [5 1] are equal

bEq = isequal(a,b);

if ~bEq && numel(a) == numel(b) && (any(isnan(a(:))) || any(isnan(b(:))))
    bNaN = isnan(a(:)) | isnan(b(:));
    bEq = isequal(a(~bNaN), b(~bNaN));
end


end


function [bIsfld, FldNm] = issubfieldCaseIns(FldNames, FldNm)
% issubfieldCaseIns checks if a field with name FldNm exists in field names FldNames, but case-insensitively


% First check if there is a case-sensitive match
if sum(cellfun(@(Nm) strcmp(Nm, FldNm), FldNames)) == 1
    bIsfld = true;
    return
end

% Else: Try case-insensitive
bEq = cellfun(@(Nm) strcmpi(Nm, FldNm), FldNames); % Find FldNm in FldNames

bIsfld = sum(bEq) == 1;
if sum(bEq) > 1
    error('Bug in subfieldnames? Name %s matched %i times', FldNm, sum(bEq));
end

if bIsfld
    FldNm = cell2mat(FldNames(bEq));
end

end