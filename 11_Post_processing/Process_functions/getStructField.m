function [ Fields, bFldOk ] = getStructField( Struct, FieldName, bCellOutput )
%getStructField returns all fields in a struct array, as built-in getfield() only works for scalar
%structs
%
%% INPUTS
% Struct    [m x n] struct (array)
% FieldName name of the requested field as string or as cell array of strings (in this case Struct must be a vector)
% bCellOut  Boolean indicating that a cell array is requested as output
%
%% OUTPUTS
% Fields    [m x n] Matrix (or cell array for non-scalar contents) with field content
% bFldOk    [1 x nFieldNames] boolean matrix indicating that the field exists (in at least Struct(1))

%% HISTORY
% 27-Feb-19, RWu: Added bScalStruct to enable other (non-structure) objects such as graphs
% 11-May-18, RWu: Added islogical to check for scalar fields, introduced cell2matObj
% 18-Apr-18, RWu: Avoid cell2mat if numel(Fields) == 1, as cell2mat fails for cells and objects
% 24-Jan-18, RWu: Added check for each element in Struct if the fields exist, and enabled bCellOutput = false
%                 for [1 x 1] struct with fields that are cell arrays
% 14-Dec-17, RWu: Labelled warnings
% 01-Dec-17, RWu: Enabled extraction of scalar struct without making them cell arrays, and added check for struct size
% 23-Nov-17, RWu: Added possibility of referencing sub-struct fields, e.g. Struct.Fld1.Fld2.Fld3 by specifying
%                 '.Fld1.Fld2.Fld3' as FieldName, and added bFldOk as output
% 05-Jul-17, RWu: Added possibility of getting multiple fields in a struct vector
% 29-Jun-17, RWu: Added bCellOutput
% 22-May-17, RWu: Created

%% (1) Initialize

if nargin < 3
    bCellOutput = false;
end

StructSize = size(Struct);
bScalStruct = all(StructSize == 1); % Boolean indicating that the struct is scalar
Fields = nan(StructSize); % Initialize dummy output if some error happens
if bCellOutput
    Fields = num2cell(Fields);
end

bMultipleFields = false;
if iscell(FieldName)
    bMultipleFields = true;
    if sum(StructSize > 1) > 1
        warning('gtFldStruct:Sz','Multiple field names (%s) were requested, but the struct %s is a matrix (size [%s]). No data are loaded',...
            strjoin(FieldName, ', '), inputname(1), num2str(StructSize))
        bFldOk = false(1, numel(FieldName));
        return
    end
end

% Check if the field exists
if bMultipleFields
    bNotExist = false(size(FieldName));
    for iFld = 1:numel(FieldName)
        if ~issubfield(Struct(1), FieldName{iFld})
            bNotExist(iFld) = true;
        end
    end
    
    if any(bNotExist)
        warning('gtFldStruct:NoFlds','Fields [%s] do not exist in struct %s. They are not loaded', ...
            strjoin(FieldName(bNotExist), ', '), inputname(1));
        if all(bNotExist)
            return
        end
    end
    bFldOk = ~bNotExist; % Define output
elseif (bScalStruct && ~issubfield(Struct, FieldName)) || ...
        (~bScalStruct && all(all(arrayfun(@(Struct) ~issubfield(Struct, FieldName), Struct))))
    warning('gtFldStruct:NoFld','Field %s does not exist in struct %s.', FieldName, inputname(1));
    bFldOk = false; % Field exists in none of the Struct
    return
else
    bFldOk = true;
end

%% (2) Get all fields

if bMultipleFields % (a) Multiple fields out of a struct vector
    % Check if Struct is a row vector (put fields in rows)
    bRow = StructSize(1) == 1;
    
    Fields = cell(numel(FieldName),max(StructSize));
    bScalar = true; % Boolean indicating that all field contents are scalar
    
    for i = 1:numel(FieldName)
        for j = 1:max(StructSize)
            if issubfield(Struct(j), FieldName{i})
                Fields{i,j} = eval(['Struct(j).',FieldName{i},';']);
                if ~isscalar(Fields{i,j}) || (~isnumeric(Fields{i,j}) && ~isstruct(Fields{i,j}))
                    bScalar = false;
                end
            end
        end
    end
    
    % Transpose the output if the struct was a column vector
    if ~bRow
        Fields = Fields';
    end
    
else % (b) Single field out of a struct matrix
    Fields = cell(StructSize);
    bScalar = true; % Boolean indicating that all field contents are scalar
    if bScalStruct
        Structij = 'Struct'; % Expression to get Struct(i,j)
    else
        Structij = 'Struct(i,j)';
    end
    
    for i = 1:StructSize(1)
        for j = 1:StructSize(2)
            if eval(['issubfield(',Structij, ', FieldName)'])
                Fields{i,j} = eval([Structij,'.',FieldName,';']);
                if prod(StructSize) > 1 && (~isscalar(Fields{i,j}) || ...
                        (~isnumeric(Fields{i,j}) && ~isstruct(Fields{i,j})) && ~islogical(Fields{i,j}))
                    bScalar = false;
                end
            end
        end
    end
end

if ~bCellOutput && bScalar % Convert cell to normal matrix if all fields are scalar and cell output is not requested
    try
        if numel(Fields) == 1
            Fields = Fields{1};
        else
            Fields = cell2matObj(Fields);
        end
    catch err
        warning('An error occurred during conversion of contents from cell to matrix.\n%s',...
            getReport(err))
    end
end

end

function bField = issubfield(Struct, FieldName, eCheckEmpty)
% issubfield checks the existence of a (sub)field FieldName in Struct
% 
%% INPUTS
% Struct        [m x n] struct
% FieldName     [1 x nFlds] cell array with field names to be tested
% eCheckEmpty   [1 x 1] enumeration indicating that one should also check if the fields are non-empty.
%               Default: 0 = do not check, 1 = all must be non-empty, 2 = at least one must be non-empty
%
%% OUTPUTS
% bField        [1 x nFlds] logical array indicating that the fields exist in Struct 
%               (and, if eCheckEmpty = true, if it is non-empty in all dimensions of Struct

%% HISTORY
% 27-Feb-19, RWu: Enabled checks if graph fields are non-empty
% 30-Nov-18, RWu: To enable finding fields in graph objects, try both introducing (1) and, if not
% successful, without
% 10-Aug-18, RWu: Bugfix: Introduce '(1)' before every dot
% 03-Jul-18, RWu: Converted bCheckEmpty to eCheckEmpty
% 29-Jun-18, RWu: Added documentation

%% (1) Initialisation

if nargin < 3 || isempty(eCheckEmpty)
    eCheckEmpty = 0;
end

% Convert logical to double
eCheckEmpty = double(eCheckEmpty);

if iscellstr(FieldName)
    bField = cellfun(@(Nm) issubfield(Struct, Nm, eCheckEmpty), FieldName);
    return
end

% Replace any dots in FieldName by (1).
FieldName0 = FieldName; % Save original field name
iDot = strfind(FieldName,'.');
if ~isempty(iDot)
    % Keep all dots which do not have a (i) before
    iDot(strcmp(FieldName(iDot-1),')')) = [];
    for j = numel(iDot):-1:1
        FieldName = [FieldName(1:iDot(j)-1), '(1)', FieldName(iDot(j):end)];
    end
end

% Initialise the expression to check for non-emptiness in paragraph (3): 'Struct(iS).' 
IsemptyInput = 'Struct(iS).';

%% (2) Check if the field exists in Struct

bField = true;
try
    eval(['Struct(1).', FieldName, ';']);
catch err
    if strcmpi(err.identifier, 'MATLAB:graphfun:graph:ScalarObject')
        try
            eval(['Struct.', FieldName0, ';']);
            FieldName = FieldName0;
            if numel(Struct) == 1
                IsemptyInput = 'Struct.';
            end
        catch 
            bField = false;
            return
        end
    else
        bField = false;
        return
    end
end

%% (3) Check if it is non-empty

if eCheckEmpty > 0
   for iS = 1:numel(Struct)
       if eval(['isemptyObj(', IsemptyInput, FieldName, ');'])
           if eCheckEmpty == 1 % All must be non-empty which is not fulfilled -> Set to false and return
               bField = false;
               return
           end
       else % Field is non-empty -> return if eCheckEmpty = 2, because at least 1 non-empty field is required
           if eCheckEmpty == 2
               return
           end           
       end
   end
end
end


function [m] = cell2matObj(c)
%CELL2MATOBJ same functionality as cell2mat, but tries to convert object arrays as well, and checks if the
%input is not already something but a cell. For struct, the fields are re-ordered


%% HISTORY
% 28-Feb-19, RWu: Treated trivial case of single cell array
% 17-Aug-18, RWu: Introduced padStr adjustment for cellstr
% 02-Aug-18, RWu: Introduced catfor to deal with ndsdpvar

if ~iscell(c)
    m = c;
    return
end

try
    % Check if the cell array has only 1 element -> Extract as c{1}
    if numel(c) == 1
        m = c{1};
        return
    end
    
    % Check which entries of c are structs
    bStruct = cellfun(@isstruct, c);
    c(bStruct) = cellfun(@orderfields, c(bStruct), 'UniformOutput', false); 
    
    m = cell2mat(c);
catch err
    if strcmpi(err.identifier,'MATLAB:cell2mat:UnsupportedCellContent') || ...
        strcmpi(err.identifier, 'MATLAB:cell2mat:MixedDataTypes')
        m = cell2matObjRWu(c);
    elseif iscellstr(c) && strcmpi(err.identifier,'MATLAB:catenate:dimensionMismatch')
        m = cell2mat(padStr(c));
    elseif all(bStruct(:)) && strcmpi(err.identifier,'MATLAB:cell2mat:InconsistentFieldNames')
        % Get field names present in all cells of Struct
        FldNames = unique(cell2matObj(cellfun(@fieldnames, c(:),'UniformOutput',false)));
        c = cellfun(@(a) orderfields(addStructFields(a, FldNames)),c, 'UniformOutput',false);
        m = cell2mat(c);
    else
        rethrow(err);
    end
end

end


function m = cell2matObjRWu(c)
% Code copied from built-in cell2mat function

% If cell array is 2-D, execute 2-D code for speed efficiency
if ismatrix(c)
    rows = size(c,1);
    cols = size(c,2);   
    if (rows < cols)
        m = cell(rows,1);
        % Concatenate one dim first
        for n=1:rows
            m{n} = cat(2,c{n,:});
        end
        % Now concatenate the single column of cells into a matrix
        m = cat(1,m{:});
    else
        m = cell(1, cols);
        % Concatenate one dim first
        for n=1:cols
            m{n} = cat(1,c{:,n});
        end    
        % Now concatenate the single column of cells into a matrix
        m = cat(2,m{:});
    end
    return
end

csize = size(c);
% Treat 3+ dimension arrays

% Construct the matrix by concatenating each dimension of the cell array into
%   a temporary cell array, CT
% The exterior loop iterates one time less than the number of dimensions,
%   and the final dimension (dimension 1) concatenation occurs after the loops

% Loop through the cell array dimensions in reverse order to perform the
%   sequential concatenations
for cdim=(length(csize)-1):-1:1
    % Pre-calculated outside the next loop for efficiency
    ct = cell([csize(1:cdim) 1]);
    cts = size(ct);
    ctsl = length(cts);
    mref = {};

    % Concatenate the dimension, (CDIM+1), at each element in the temporary cell
    %   array, CT
    for mind=1:prod(cts)
        [mref{1:ctsl}] = ind2sub(cts,mind);
        % Treat a size [N 1] array as size [N], since this is how the indices
        %   are found to calculate CT
        if ctsl==2 && cts(2)==1
            mref = {mref{1}};
        end
        % Perform the concatenation along the (CDIM+1) dimension
        try
            ct{mref{:}} = cat(cdim+1,c{mref{:},:});
        catch
            ct{mref{:}} = catfor(cdim+1,c(mref{:},:));
        end
    end
    % Replace M with the new temporarily concatenated cell array, CT
    c = ct;
end

% Finally, concatenate the final rows of cells into a matrix
try
    m = cat(1,c{:});
catch
    m = catfor(1, c(:));
end

end


function A = catfor(dim, cell)
% catfor concatenates all entries of cell along dimension dim with a for-loop

A = cell{1};

for iA = 2:numel(cell)
    A = cat(dim, A, cell{iA});
end

end

