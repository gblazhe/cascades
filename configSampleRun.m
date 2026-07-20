function [ cp ] = configSampleRun( )
% This scripts serves for testing the CFS to test selected contingencies


    %% Provide your set of contingencies and hours
    % Branch contingencies
    % cp.contBranchList = {{[13; 101; 56], [22; 31]}, {[4 14], []}};
    %cp.contBranchList = {{[16;723;889;3065;3345;3615]}};
    % cp.contBranchList = {{[21;25;486;2403]}};
    cp.contBranchList = {{[93]}}; 

    % Gen contingencies
    % cp.contGenList = {{[2],[15]}, {[3],[4]}};  
    cp.contGenList = {{[]}}; 

    % Gen derated states
    % cp.contGenListDer = {
    %                     {[27,28], [54]; [0.3,0.4], [0.05]}, ...
    %                     {[54], [27,28]; [0.02], [0.0,0.0]}
    %                     };
    % If it is empty, use the following code: 2 cells with two empty sets of
    % contingencies. Read the instructions below.
    %cp.contGenListDer = cell(1,2);
    %cp.contGenListDer(:) = {cell(2,2)};
    cp.contGenListDer = {{[];[]}}; 

    % Hours
    %cp.simHours = [141];
    cp.simHours = [347];

    % NOTE: Single sets of brackets "{}" denotes one cell where sets of 
    % contingencies are given in "[]". The number sets of contingencies in 
    % each sell must be the same. Use double brackets even when only one 
    % cell with sets of contingencies is provided, e.g., {{[12;13], [8], [22;27]}}. 
    % An example of two cells with sets of contingencies is the following:
    % {{[12;13], [8]}, {[4 14], [7]}}. Each cell in this cell array
    % represent one hour. The number of hours must be equal with the number 
    % of cells. In this example there are two cells, which means 2 hours
    % should be provided. Each of the cells has two sets of contingencies.
    % The sets of contingencies in each cell must be the same! Even if thy 
    % are empty!

end
