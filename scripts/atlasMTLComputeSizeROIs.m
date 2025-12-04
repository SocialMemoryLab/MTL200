%% Script to compute the sizes of hand drawn MTL subregions

studyDir = '/mnt/sml_share/HCP/derivatives'; 

subjList = dir([studyDir '/phase1/sub-*']);
subjListNames = {subjList.name};
subjects = cell(length(subjListNames),1);
for f = 1:length(subjListNames)
    subjectID = subjListNames{f}(5:end); 
    subjects{f} = subjectID;
end
subjects = subjects(1:end)';

hemis = {'L', 'R'};
segNames = {'TP','PRC','ERC','PHC'}; 

volCell = {};
for s=1:length(subjects)
    subjID = subjects{s};
    roiDir = [studyDir '/phase1/sub-' subjID '/roi'];
    for r=1:length(segNames)
        for h=1:2
            [~,tmp] = fpp.util.system(['fslstats ' [roiDir '/sub-' subjID '_space-individual_res-p7_desc-handDrawn' ...
                hemis{h} segNames{r} '_mask.nii.gz'] ' -V']);
            tmp = str2num(strtrim(tmp));
            volume = tmp(2);

            volCell = [volCell; {subjID, hemis{h}, segNames{r}, volume}];
        end
        disp(['Finished ' segNames{r}]);
    end 
end 
volTable = cell2table(volCell, 'VariableNames', {'SubjectID', 'Hemisphere', 'SegmentationName', 'Volume'});

meanVols = groupsummary(volTable,["Hemisphere","SegmentationName"],["mean","std","max","min"],"Volume");
disp(meanVols);

writetable(volTable,[studyDir '/fpp/group/atlasMTL/MTLVols.csv']);

%% Find low volumes

vols = readtable([studyDir '/fpp/group/atlasMTL/MTLVols.csv']);
ERCVolsIdx = strcmp(vols{:,3}, 'ERC');
ERCVols = vols(ERCVolsIdx,:);
sortedVolsERC = sortrows(ERCVols,'Volume','ascend');

PRCVolsIdx = strcmp(vols{:,3}, 'PRC');
PRCVols = vols(PRCVolsIdx,:);
sortedVolsPRC = sortrows(PRCVols,'Volume','ascend');

%% Perform paired t-tests

ERCtable = volTable(strcmp(volTable.SegmentationName, 'ERC'), {'SubjectID', 'Hemisphere', 'SegmentationName', 'Volume'});
LERCtable = ERCtable(strcmp(ERCtable.Hemisphere, 'L'), 'Volume');
LERCtable = renamevars(LERCtable, 'Volume', 'Volume_L');
RERCtable = ERCtable(strcmp(ERCtable.Hemisphere, 'R'), 'Volume');
RERCtable = renamevars(RERCtable, 'Volume', 'Volume_R');
ERCtable = [LERCtable, RERCtable];
ERCarray = table2array(ERCtable);

disp('------ERC Stats------')
[h,p,ci,stats] = ttest(ERCarray(:,1), ERCarray(:,2));
fprintf('L mean = %.2f, R mean = %.2f, t(%d) = %.2f, p = %.4f\n', ...
        mean(ERCarray(:,1)), mean(ERCarray(:,2)), stats.df, stats.tstat, p);
fprintf('STD Left: %.2f, STD Right: %.2f\n', std(ERCarray(:,1)), std(ERCarray(:,2)));

PRCtable = volTable(strcmp(volTable.SegmentationName, 'PRC'), {'SubjectID', 'Hemisphere', 'SegmentationName', 'Volume'});
LPRCtable = PRCtable(strcmp(PRCtable.Hemisphere, 'L'), 'Volume');
LPRCtable = renamevars(LPRCtable, 'Volume', 'Volume_L');
RPRCtable = PRCtable(strcmp(PRCtable.Hemisphere, 'R'), 'Volume');
RPRCtable = renamevars(RPRCtable, 'Volume', 'Volume_R');
PRCarray = table2array([LPRCtable, RPRCtable]);

disp('------PRC Stats------')
[h,p,ci,stats] = ttest(PRCarray(:,1), PRCarray(:,2));
fprintf('L mean = %.2f, R mean = %.2f, t(%d) = %.2f, p = %.4f\n', ...
        mean(PRCarray(:,1)), mean(PRCarray(:,2)), stats.df, stats.tstat, p);
fprintf('STD Left: %.2f, STD Right: %.2f\n', std(PRCarray(:,1)), std(PRCarray(:,2)));

PHCtable = volTable(strcmp(volTable.SegmentationName, 'PHC'), {'SubjectID', 'Hemisphere', 'SegmentationName', 'Volume'});
LPHCtable = PHCtable(strcmp(PHCtable.Hemisphere, 'L'), 'Volume');
LPHCtable = renamevars(LPHCtable, 'Volume', 'Volume_L');
RPHCtable = PHCtable(strcmp(PHCtable.Hemisphere, 'R'), 'Volume');
RPHCtable = renamevars(RPHCtable, 'Volume', 'Volume_R');
PHCarray = table2array([LPHCtable, RPHCtable]);

disp('------PHC Stats------')
[h,p,ci,stats] = ttest(PHCarray(:,1), PHCarray(:,2));
fprintf('L mean = %.2f, R mean = %.2f, t(%d) = %.2f, p = %.4f\n', ...
        mean(PHCarray(:,1)), mean(PHCarray(:,2)), stats.df, stats.tstat, p);
fprintf('STD Left: %.2f, STD Right: %.2f\n', std(PHCarray(:,1)), std(PHCarray(:,2)));

TPtable = volTable(strcmp(volTable.SegmentationName, 'TP'), {'SubjectID', 'Hemisphere', 'SegmentationName', 'Volume'});
LTPtable = TPtable(strcmp(TPtable.Hemisphere, 'L'), 'Volume');
LTPtable = renamevars(LTPtable, 'Volume', 'Volume_L');
RTPtable = TPtable(strcmp(TPtable.Hemisphere, 'R'), 'Volume');
RTPtable = renamevars(RTPtable, 'Volume', 'Volume_R');
TParray = table2array([LTPtable, RTPtable]);

disp('------TPC Stats------')
[h,p,ci,stats] = ttest(TParray(:,1), TParray(:,2));
fprintf('L mean = %.2f, R mean = %.2f, t(%d) = %.2f, p = %.4f\n', ...
        mean(TParray(:,1)), mean(TParray(:,2)), stats.df, stats.tstat, p);
fprintf('STD Left: %.2f, STD Right: %.2f\n', std(TParray(:,1)), std(TParray(:,2)));
