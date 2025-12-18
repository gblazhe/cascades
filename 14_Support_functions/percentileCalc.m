function [ x ] = percentileCalc(  arr, pct )
%% Function to accurately calculate percentile

len = length(arr);
    ind = floor(pct/100*len);
    newarr = sort(arr);
    x = newarr(ind);