function plotElGrid( data, casStage, coordinates, ix )
% PLOTELGRID used for creating a geographical representation (graph)
% of the electrical grid based on the bus (node) coordinates. The function
% also shades (highlights) the disconnected lines.

% Inputs:
% data          data structure containing the power system
% casStage      data structure containing the worst cascading stages
% coordinates   [Nbus x 3] a matrix containing the bus number, latitude, and longitude of the power system buses
% ix            stage counter

% Outputs:      a figure of the grid, where the lines from the current stage (i) are shaded (highlight) 

%% History of changes/modifications/upgrades
% When              % Who                % What
% 27.06.2018        B. Gjorgiev / R.Wu   Created - based on previous version crated by R.Wu.
% 03.12.2025        B. Gjorgiev          Upgraded for robustness when bus number are not sorted or consecutive.

    %% Flags
    % Simplify graph: remove double edges (lines)
    simp = 1;
    % 0 do not simplify the graph
    % 1 simplify the graph

    % Plot indices
    inds = 0;
    % 0 without indices
    % 1 with bus indices
    % 2 with branch indices
    % 3 with both indices

    %% Initialize
    branch = data.branch;            % get branch data
    branch(branch(:,11)==0,:) = [];  % remove offline lines if any
    LineEndNodes = branch(:,[1 2]);  % get connections
    
    % NOTE! Only the online lines are plotted!
    
    %% Find disconnected edges (lines form the cascading stage)
    getAllstages = casStage.outStage(1:ix);                    % get all stages until the current iteration
    combCell     = {cat(1,getAllstages{:})};                  % combine the cells in to a single cell
    stage        = cell2mat(combCell);                        % convert from cell to mat
    % shade      = reshape(data.branch(stage,[1 2])',[],1)';  % get the edges (lines) to be shaded
    
    % NOTE! The original line data is used (with the offline lines),
    % because the line numbering includes all branches!
    
    %% Get the current DNS
    dns = casStage.dnsStage(ix);
    
    %% Create graph

    % Node table (node names can be string)
    NodeTable = table(string(coordinates(:,1)), coordinates(:,2), coordinates(:,3), 'VariableNames', {'Name','XCoordinate','YCoordinate'});
    
    % Edge endpoints (N×2 cell array of char)
    EndNodes = cellstr(string(LineEndNodes));
    % Edge labels (N×1 cell array of char)
    BranchNames = cellstr(string(find(data.branch(:,11)~=0)));
    % Edge table
    EdgeTable = table(EndNodes, BranchNames, 'VariableNames', {'EndNodes','BranchName'});

    % Create the graph
    switch simp
        case 0
            % Without simplification
            Graph = graph(EdgeTable, NodeTable);
        case 1
            % With simplification
            Graph = simplify(graph(EdgeTable, NodeTable));
    end

    %% Plot the grid
    switch inds
        case 0
            % Just a pure topological plot
            h = plotGraph(Graph,'','',{'XCoordinate','YCoordinate'});
        case 1
            % Plot the bus and branch indices as well to make sure the plot is correct
            h = plotGraph(Graph,'Name','',{'XCoordinate','YCoordinate'});
        case 2
            % Plot the bus and branch indices as well to make sure the plot is correct
            h = plotGraph(Graph,'','BranchName',{'XCoordinate','YCoordinate'});
        case 3
            % Plot the bus and branch indices as well to make sure the plot is correct
            h = plotGraph(Graph,'Name','BranchName',{'XCoordinate','YCoordinate'});
    end
    
    % Set title
    % t = title(['Stage: ' ,num2cell(i), ' DNS: ',dns]);
    % t.Color = 'red';
    % t.FontSize = 15;   
    l = legend('show');
    l.String = "Network graph";
    l.Title.String = string({'Stage: ', num2str(ix), 'DNS: ', num2str(cell2mat(dns))});
    l.Title.Color = 'red';
    l.FontSize = 15;
    l.Location = 'Northwest';
    set(gca, 'xtick',[], 'ytick',[])
    
    % Highlight the edges
    % Get the edges (lines) to be shaded)
    [isEdgeHighLight, idxEdgeHighlight] = ismember(string(stage), Graph.Edges.BranchName); % Association via branch name
    % In case edges got removed in simplification step (see variable simp), try to associate missing indices via EndNodes
    [~, idxEdgeHighlight2] = ismember(sort(string(data.branch(stage,[1 2])), 2), sort(string(Graph.Edges.EndNodes), 2), 'rows');
    idxEdgeHighlight(~isEdgeHighLight) = idxEdgeHighlight2(~isEdgeHighLight);    
    highlight(h,'Edges', idxEdgeHighlight','EdgeColor', 'r', 'LineWidth', 5)

    drawnow
end
