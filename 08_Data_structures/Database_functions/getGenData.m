% =========================================================================
%>
%> (c)ETH Zürich 2018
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
%> @brief get generator configuration from database wrapped 
%<        nexus.getGeneratorData procedure
%> 
%>      idGenConfig: DB config Identifier 
%> @out infoTable: generatorData table
% =========================================================================
function infoTable = getGenData(conn,idGenConfig)

infoTable = fetch(conn,['call getGeneratorData(',int2str(idGenConfig),')']);


end
