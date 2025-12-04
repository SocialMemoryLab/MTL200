
%% Display correlation matrix as barplot

corrMat = '/mnt/sml_share/HCP/derivatives/fpp/group/atlasMTL/space-fsLR_den-32k_desc-DU15NET_PriorRestROICorrUpdated.mat';
load(corrMat);

regions = {'DN-A','DN-B','LANG','FPN-A','FPN-B','SALPMN','CG-OP',... 
    'dATN-A','dATN-B','PM-PPr','SMOT-A','SMOT-B','AUD','VIS-C','VIS-P', ... 
    'LTPC','LERC','LPRC','LPHC','RTPC','RERC','RPRC','RPHC'};

netColors = {[100 49 73],[205 61 77],[11 47 255],[240 147 33],[228 228 0],[254 188 232],[184 89 251],...
    [10 112 33],[98 206 61],[66 231 206],[73 145 175],[27 179 242],[231 215 165],[119 17 133],[170 70 125]};

for c=1:length(netColors)
    netColors{c} = netColors{c}/255;
end 

avgCorrMat = mean(corrMat,3);
stdCorrMat = std(corrMat, 0, 3)/sqrt(size(corrMat,3)); 

f = figure;
set(f, 'Position', [100, 100, 1600, 900]);
t = tiledlayout(f, 4, 2, 'TileSpacing', 'loose', 'Padding', 'loose','TileIndexing', 'columnmajor');
%sgtitle(t, 'Parcel-wise functional connectivity with individual cortical networks', 'FontSize', 15);
xlabel(t,'Network','FontSize', 15)
%ylabel(t,'r','FontSize',15)

for r = 16:23
    nexttile;
    region_mean = avgCorrMat(r,1:15);
    region_std = stdCorrMat(r,1:15);
    
    b = bar(region_mean);
    b.FaceColor = 'flat';
    b.CData = vertcat(netColors{1:15}); 

    hold on
    errorbar(1:15, region_mean, region_std, 'k.', 'LineWidth', 1, 'HandleVisibility', 'off');
    xticks([])
    hold off
    
    axis padded
    %title(regions{r}, 'FontSize',10);
end

% Create new figure for legend
f2 = figure;
ax = axes(f2); 

% Create dummy bars
dummyBars = gobjects(1, 15);
hold on;
for i = 1:15
    dummyBars(i) = bar(ax, NaN, NaN, 'FaceColor', netColors{i}, 'EdgeColor', 'none', 'HandleVisibility', 'on');
end
hold off;

% Assign the legend to the new axes inside f2
legend(ax, dummyBars, regions(1:15), 'Location', 'southoutside', 'Orientation', 'vertical', ...
    'NumColumns', 5, 'FontSize', 10);

exportgraphics(f, '/mnt/sml_share/HCP/derivatives/fpp/group/atlasMTL/FCNetCorrPlot.png', 'BackgroundColor', 'none');

%% Test for significant region-by-network interactions

corrMat = '/mnt/sml_share/HCP/derivatives/fpp/group/atlasMTL/space-fsLR_den-32k_desc-DU15NET_PriorRestROICorr.mat';
load(corrMat);

% Define indices for regions and networks
regionIdx = 16:23;   
regionIDs = 1:8;
networkIdx = 1:15; 

regions = {'DN-A','DN-B','VIS-C','VIS-P','CG-OP','SMOT-A','SMOT-B','AUD',... 
     'PM-PPr','dATN-A','dATN-B','LANG','FPN-A','FPN-B','SALPMN','LTP','LPRC','LERC', 'LPHC', ...
     'RTP','RPRC', 'RERC', 'RPHC'};

% Initialize arrays to store data
regionID = [];
networkID = [];
subjID = [];
correlationValue = [];

% Loop through regions and networks to extract correlations
for subj = 1:size(corrMat,3)
    for reg = regionIdx
        for net = networkIdx
            subjID = [subjID; subj];
            regionID = [regionID; regions(reg)];
            networkID = [networkID; regions(net)];
            correlationValue = [correlationValue; corrMat(net, reg, subj)];
        end
    end
end

dataTable = table(correlationValue, regionID, networkID, subjID, ...
    'VariableNames', {'y', 'ROI', 'Network', 'Subject'});
dataTable.ROI = categorical(dataTable.ROI);
dataTable.Network = categorical(dataTable.Network);
dataTable.Subject = categorical(dataTable.Subject);

% Linear mixed effects model
y = dataTable.y;
group = {dataTable.ROI, dataTable.Network};
lmeFormula = 'y ~ ROI*Network + (1|Subject)';
lmeResults = fitlme(dataTable,lmeFormula);
disp(anova(lmeResults))
