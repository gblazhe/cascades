% =========================================================================
%>
%> (c)ETH Z�rich 2018
%>
%> 
%> 
%> author : Philipp Fortenbacher
%> email: fortenbacher@fen.ethz.ch
%>
%> project : Nexus
%> 
%> 
%> ========================================================================
%> 
%> @brief get load configuration from database wrapped 
%<        nexus.getLoadData procedure
%> 
%>      idLoadConfig:  idLoadConfig Identifier
%> @out infoTable: loadData table
% =========================================================================
function infoTable = getLoadData(conn,idLoadConfig)

setdbprefs('DataReturnFormat','table')  % ensures the fetch commands return data as Tables (not Cell Arrays)

infoTable = fetch(conn,['call getLoadData(',int2str(idLoadConfig),')']);


end
