function [ h ] = plotGraph( Graph, NodeLblFieldName,EdgeLblFieldName, XYFields, varargin )
%PLOTGRAPH plots a graph and labels its nodes if there are any fields in the list
%
%% INPUTS
% Graph             Graph object
% NodeLblFieldName  Name of the field which should be used for labels in Graph.Nodes
% EdgeLblFieldName  Name of the field which should be used for labels in Graph.Nodes
% XYFields          2-element cell array containing the fields with X and Y coordinates for plotting
% varargin          Following name-value pairs:
% 'directed'        [1 x 1] Boolean indicating whether the links should be plotted with directed arrows
% 'EdgeColor'       [1 x 3] edge color. EdgeCData takes priority
% 'NodeColor'       [1 x 3] node color. NodeCData takes priority
% 'LineStyle'       Line style (see graph plot documentation)
% 'LineWidth'       Line width in point units (see graph plot documentation)
% 'Marker'          Marker type (eg 'o') (see graph plot documentation)
% 'MarkerSize'      Marker size in point units (see graph plot documentation)
% 'NodeCData'       [numnodes x 1] vector with color values, which are interpolated within the current colour
%                   map. 
% 'EdgeCData'       [numedges x 1 vector with values for edge colors, which are interpolated within the
%                   current color map. 

%% OUTPUTS
% h                 Handle to the (graph) plot object

%% HISTORY
% 15-May-18, RWu: Added check for strings
% 07-Dec-17, RWu: Added new inputs, removed separate treatment for geographical plots
% 24-Oct-17, RWu: Updated interface of labelFeatures (removed bPoint)
% 20-Oct-17, RWu: Added EdgeLblFieldName
% 11-Aug-17, RWu: Added XYFields
% 07-Jun-17, RWu: Created

%% (1) Initialization

% Parse varargin
if nargin < 5
    varargin = {};
end
VarargInputs = {
    'EdgeColor', 'numeric', [], [1 3];...
    'NodeColor', 'numeric', [], [1 3];...
    'LineStyle', 'char', '-',[];...
    'LineWidth', 'numeric', 0.5, 1;...
    'Marker', 'char', 'o', [];
    'MarkerSize', 'numeric', 3, 1;...
    'EdgeCData', 'numeric', [], numedges(Graph);...
    'NodeCData', 'numeric', [], numnodes(Graph);...
    'ColorMap', 'function_handle', [], [];...
    };


[EdgeColor, NodeColor, LineStyle, LineWidth, Marker, MarkerSize, EdgeCData, NodeCData, ColorMap] = parseVarargin(varargin, VarargInputs); % Parse name value pairs in varargin

% Place all non-empty inputs in varargPlot, the cell array for plotting functions
varargPlot = {};
varargPlotNames = VarargInputs(1:end-1,1)'; % Define variable names which will be used as inputs to plot
for iArg = 1:numel(varargPlotNames)
    if eval(['~isempty(', varargPlotNames{iArg},')'])
        % Add the current argument to the list for plot
        varargPlot = eval(['[varargPlot, {''', varargPlotNames{iArg}, ''', ', varargPlotNames{iArg},'}];']);
    end
end


% Get LabelFieldName if not defined
NodeFields = Graph.Nodes.Properties.VariableNames;
if nargin < 2 % Default: Label nodes by their first property
    if numel(NodeFields) >= 1
        NodeLblFieldName = NodeFields{1};
    else
        NodeLblFieldName = []; % No extra properties, no labels
    end
end

NodeLabels = {};
if ~isempty(NodeLblFieldName)
    try
        NodeLabels = Graph.Nodes.(NodeLblFieldName);
        if iscellstr(NodeLabels)
            % Ok
        elseif isnumeric(NodeLabels) || islogical(NodeLabels)
            NodeLabels = cellstr(num2str(NodeLabels));
        elseif ischar(NodeLabels) || isstring(NodeLabels)
            NodeLabels = cellstr(NodeLabels);
        else
            error('Data type "%s" not supported when converting table contents to cellstr', class(NodeLabels));
        end
        
    catch err
        warning('Converting Field "%s" to cell array of strings failed. Message: %s', NodeLblFieldName, ...
            err.message)
        NodeLabels = {};
    end
end

if nargin < 3 % Do not label edges by default
    EdgeLblFieldName = [];
end
    

EdgeLabels = {};
if ~isempty(EdgeLblFieldName)
    try
        EdgeLabels = Graph.Edges.(EdgeLblFieldName);
        if iscellstr(EdgeLabels)
            % Ok
        elseif isnumeric(EdgeLabels) || islogical(EdgeLabels)
            EdgeLabels = cellstr(num2str(EdgeLabels,'%g'));
        elseif ischar(EdgeLabels) || isstring(NodeLabels)
            EdgeLabels = cellstr(EdgeLabels);
        else
            error('Data type "%s" not supported when converting table contents to cellstr', class(EdgeLabels));
        end
        
    catch err
        warning('Converting Field "%s" to cell array of strings failed. Message: %s', EdgeLblFieldName, ...
            err.message)
        EdgeLabels = {};
    end
end

% Add edge and node labels to varargPlot
varargPlot = [varargPlot, {'EdgeLabel', EdgeLabels, 'NodeLabel', NodeLabels}];

if nargin >= 4 && ~isempty(XYFields)
    % Type and size check
    if ~iscellstr(XYFields) || numel(XYFields) ~= 2
        warning('XYFields (class %s, size [%s]) must be a 2-element cell array of strings. XYFields are ignored',...
            class(XYFields), num2str(size(XYFields)))
    else
        bFound = cellfun(@(a) ~isempty(findStrInCellArray(NodeFields, a)), XYFields);
        if  all(bFound) % Check if both fields are defined
            XData = Graph.Nodes.(XYFields{1});
            YData = Graph.Nodes.(XYFields{2});
            varargPlot = [varargPlot, {'XData', XData, 'YData', YData}];
        else
            warning('Field(s) %s are not defined in Graph.Nodes, XYFields are ignored.', strjoin(XYFields(~bFound), ', '))
        end
    end
end


%% (2) Plotting

if nargout > 0
    h = plot(Graph, varargPlot{:}); % Create the plot   
else
    plot(Graph, varargPlot{:}); % Create the plot
end

end
