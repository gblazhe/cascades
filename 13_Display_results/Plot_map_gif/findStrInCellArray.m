function [ StrFound ] = findStrInCellArray( CellArray, String )
% findStrInCellArray returns the indices of all CellArray elements which contain the input string 
% Returns [0 0] if String was not found
%
%% INPUTS
% CellArray     Cell array containing strings that should be searched (maximum 2D)
% String        String that findStrInCellArray is looking for in CellArray
%
%% OUTPUT
% StrFound      nx2 Matrix containing row and column indices of cells which contain String

%% HISTORY
% 12-Sep-2016, RWu: Added detection if CellArray{i,j} is a character array
% 20-Nov-2015, RWu: Added detection if CellArray is empty
% 01-Jul-2015, RWu: Created

%%
StrFound = [];
if ~isempty(CellArray)
    for i = 1:size(CellArray,1)
        for j = 1:size(CellArray,2)
            if ischar(CellArray{i,j}) && ~isempty(strfind(CellArray{i,j},String))
                StrFound = [StrFound; i,j]; %#ok<*AGROW>
            end
        end
    end
end

% Return [0,0] if string was not found
if isempty(StrFound)
    StrFound = zeros(1,2);
end