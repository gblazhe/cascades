% =========================================================================
%>
%> (c)ETH Zurich 2025
%>
%>
%>
%> author: Philipp Fortenbacher, Blazhe Gjorgiev, Behnam Akbari
%> email: fortenbacher@fen.ethz.ch, gblazhe@ethz.ch
%>
%> project : Nexus-e
%>
%>
%> ========================================================================
%>
%> @brief retrieves an mpc struct from the database. For now, database
%>        connection is fixed coded, in future this will be a parameter
%>
%> @in idNetworkConfig: network configuration identifier from database
%> @out mpc:            MATPOWER struct
% =========================================================================

function mpc = dataBase2mpc(idScenario,idNetworkConfig,conn)

setdbprefs('DataReturnFormat','table')  % ensures the fetch commands return data as Tables (not Cell Arrays)

[F_BUS, T_BUS, BR_R, BR_X, BR_B, RATE_A, RATE_B, RATE_C, TAP, SHIFT, BR_STATUS, ~, ~, ~, ~, ~, ~, ANGMIN, ANGMAX] = idx_brch;

[~, ~, ~, ~, BUS_I, BUS_TYPE, PD, QD, GS, BS, ~, ~, ~, BASE_KV, ZONE, VMAX, VMIN] = idx_bus;

%% Call mysql procedures that run on the mysql server

% Get line table
Line = fetch(conn,['call getBranchData(',int2str(idNetworkConfig),')']);
Line = renamevars(Line, "LineName", "Name");
lineCols = ["Ind_CrossBord", "Ind_Agg", "Ind_HVDC" "kV"]; % Columns specific to lines (not specified for transformers)

% Get trafo table
Trafo = fetch(conn,['call getTransformerData(',int2str(idNetworkConfig),')']);
trafoCols = ["tapRatio", "angle"]; % Columns specific to transformers (not specified for lines)
if isempty(Trafo)
    Trafo = Line([], :);
    Trafo{:, trafoCols} = zeros(0, numel(trafoCols));
else
    Trafo = renamevars(Trafo, "TrafoName", "Name");
end

% Join lines and transformers
Branch = outerjoin(Line, Trafo, 'MergeKeys', true, 'Type', 'full');
specificCols = [lineCols, trafoCols];
Branch(:, specificCols) = fillmissing(Branch(:, specificCols), 'constant', 0); % Replace NaN with zero

% Get bus table
%busTable  = fetch(conn,['call getBusData_v2(',int2str(idNetworkConfig),')']);   % original, when getBusData used the idNetworkConfig
Bus  = fetch(conn,['call getBusData_v2(',int2str(idScenario),')']);   % new, now getBusData uses the idScenario

% Get DB config table
configTable = fetch(conn,['SELECT * FROM networkconfiginfo where idNetworkConfig =',int2str(idNetworkConfig),';']);

%% Data assigment for mpc info
mpc.version = cell2mat(configTable.MatpowerVersion);
if isempty(mpc.version), mpc.version = '2'; end
mpc.baseMVA = configTable.baseMVA;
mpc.gridName = cell2mat(configTable.name);
mpc.year = configTable.year;

%% Data asssignment for mpc.branch
if ismember("line_type", Branch.Properties.VariableNames)
    isDc = strcmp(Branch.line_type, "DC");
else
    isDc = false(height(Branch), 1);
end

if any(isDc)
    nCol = MPTool.brch.LOSS1;
else
    nCol = MPTool.brch.LENGTH;
end
nCol = max(nCol, MPTool.brch.OLTC_LAST_MOVE);

mpc.branch = zeros(height(Branch), nCol);
mpc.branch(:,F_BUS) = Branch.idFromBus;
mpc.branch(:,T_BUS) = Branch.idToBus;

mpc.branch(:,BR_R) = Branch.r;
mpc.branch(:,BR_X) = Branch.x;
mpc.branch(:,BR_B) = Branch.b;

mpc.branch(:,RATE_A) = Branch.rateA;
mpc.branch(:,RATE_B) = Branch.rateB;
mpc.branch(:,RATE_C) = Branch.rateC;

mpc.branch(:,ANGMIN) = Branch.angmin;
mpc.branch(:,ANGMAX) = Branch.angmax;

mpc.branch(:,TAP)   = Branch.tapRatio;
mpc.branch(:,SHIFT) = Branch.angle;
mpc.branch(:,BR_STATUS) = Branch.status;

mpc.branch(:, MPTool.brch.COST)   = Branch.CandCost;
mpc.branch(:, MPTool.brch.LENGTH) = Branch.length;

if any(isDc)
    mpc.branch(:, MPTool.brch.TYPE)  = isDc;

    mpc.branch(isDc, [MPTool.brch.VF MPTool.brch.VT]) = 1; % Voltage setpoint = 1 p.u.

    % Rating
    mpc.branch(isDc, RATE_A:RATE_C) = 0;
    rating = repmat(Branch.rateA(isDc), 1, 3);
    mpc.branch(isDc, [MPTool.brch.PMIN MPTool.brch.QMINF MPTool.brch.QMINT]) = -rating;
    mpc.branch(isDc, [MPTool.brch.PMAX MPTool.brch.QMAXF MPTool.brch.QMAXT]) =  rating;

    mpc.branch(isDc, MPTool.brch.LOSS1) = Branch.loss_factor(isDc);
end

%% Data assignment for mpc.bus
mpc.bus = zeros(height(Bus),13);
mpc.bus(:,BUS_I) = Bus.idBus;

mpc.bus(ismember(Bus.BusType,{'PV'}),BUS_TYPE)= 1;
mpc.bus(ismember(Bus.BusType,{'PQ'}),BUS_TYPE)= 2;
mpc.bus(ismember(Bus.BusType,{'SL'}),BUS_TYPE)= 3;

mpc.bus(:,VMAX) = Bus.Vmax;
mpc.bus(:,VMIN) = Bus.Vmin;

mpc.bus(:,ZONE) = Bus.ZoneId;
mpc.bus(:,PD) = Bus.Pd;
mpc.bus(:,QD) = Bus.Qd;
mpc.bus(:,GS) = Bus.Gs;
mpc.bus(:,BS) = Bus.Bs;
mpc.bus(:,BASE_KV) = Bus.baseKV;

% Swiss zone number
chID = find(Bus.Country == "CH");
mpc.SwissZoneNum = Bus.ZoneId(chID(1));

%% Save other bus info

% Set order of columns for table
% colNames = {'NodeNum','NodeID','NodeCode','Country','SubRegion','MarketZone','StartYr','EndYr','Voltage','BusType','DemandShare','WindShare','SolarShare','Vmax','Vmin'};

% Prep all data for the table
NodeNum         = mpc.bus(:,BUS_I);
NodeID          = Bus.BusName;
NodeCode        = Bus.SwissgridNodeCode;
Country         = Bus.Country;
SubRegion       = Bus.SubRegion;
MarketZone      = mpc.bus(:,ZONE);
StartYr         = Bus.StartYr;
EndYr           = Bus.EndYr;
Voltage         = mpc.bus(:,BASE_KV);
BusType         = mpc.bus(:,BUS_TYPE);
DemandShare     = Bus.DemandShare;
WindShare       = Bus.WindShare;
SolarShare      = Bus.SolarShare;
Vmax            = mpc.bus(:,VMAX);
Vmin            = mpc.bus(:,VMIN);

% Put all info into table
mpc.busInfoTable = table(NodeNum,NodeID,NodeCode,Country,SubRegion,MarketZone,StartYr,EndYr,Voltage,BusType,DemandShare,WindShare,SolarShare,Vmax,Vmin);

%% Save other branch info
% Get number of lines & trafos
nlines = length(Line.idFromBus);
ntrafos = length(Trafo.idFromBus);
nLinesTrafos = nlines + ntrafos;

% Add extra variables
Branch.Ind_Trafo = [zeros(nlines,1);ones(ntrafos,1)];
Branch.LineNum = (1:nLinesTrafos)';
if ~ismember("Candidate", Branch.Properties.VariableNames)
    Branch.Candidate = zeros(nLinesTrafos, 1);
end

% Rename variables
varNames = ["Name" "LineID"
    "idFromBus" "FromNodeNum"
    "idToBus" "ToNodeNum"
    "FromBusName" "FromNodeID"
    "ToBusName" "ToNodeID"
    "FromCountry" "FromNodeCountry"
    "ToCountry" "ToNodeCountry"
    "MVA_Winter" "MVA_Limit_Winter"
    "MVA_Summer" "MVA_Limit_Summer"
    "MVA_SprFall" "MVA_Limit_SpringFall"
    "r" "Resistance"
    "x" "Reactance"
    "b" "Susceptance"
    "tapRatio" "TapMag"
    "angle" "TapAngle"
    "status" "Status"
    "Ind_Agg" "Ind_Aggreg"
    "Ind_CrossBord" "Ind_CrossBorder"];
oldVarNames = varNames(:, 1)';
newVarNames = varNames(:, 2)';
Branch = renamevars(Branch, oldVarNames, newVarNames);

% Reorder variables
originalVarOrder = ["LineNum" "LineID" "FromNodeNum" "ToNodeNum" "FromNodeID" "ToNodeID" "FromNodeCountry" "ToNodeCountry" "StartYr" "EndYr" "MVA_Limit_Winter" "MVA_Limit_Summer" "MVA_Limit_SpringFall" "Resistance" "Reactance" "Susceptance" "TapMag" "TapAngle" "Status" "Ind_CrossBorder" "Ind_Trafo" "Ind_Aggreg" "Ind_HVDC" "Candidate"];
Branch = movevars(Branch, originalVarOrder, 'Before', 1);

mpc.branchInfoTable = Branch;
end