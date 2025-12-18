function [ winterHours, springHours, summerHours, fallHours ] = seasonDates()
%SEASONDATES reads a data set on when a season starts and ends
    % Seasons start/end
    winterHours = [8005,1404]; % Winter range
    springHours = [1405,3612]; % Spring range
    summerHours = [3613,5820]; % Summer range
    fallHours   = [5821,8004]; % Fall range
end