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
%> @brief shows profile data info
%> 
%> @out infoTable: wrapped nexus.profiledata DB table
% =========================================================================
function infoTable = showProfiles(conn)

setdbprefs('DataReturnFormat','table')  % ensures the fetch commands return data as Tables (not Cell Arrays)

infoTable = fetch(conn,'SELECT idProfile,name,year,type,unit FROM profiledata');


end
