
% Wrapper for atlasMTLRestSurfConn, to compute seed-based functional
% connectivity maps in individual CIFTI space.

studyDir = '/mnt/sml_share/HCP/derivatives'; 
subjList = dir([studyDir '/phase1/sub-*']);
subjListNames = {subjList.name};
subjects = cell(length(subjListNames),1);
for f = 1:length(subjListNames)
    subjectID = subjListNames{f}(5:end); 
    subjects{f} = subjectID;
end
subjects = subjects';

hemis = {'L','R'};
segNames = {'TP','PRC','ERC','PHC'}; 

% Functional ROIs
roiSpaceStr = '_space-fsLR_den-32k';
for s=1:length(subjects)
    subjID = subjects{s};
    roiDir = [studyDir '/phase1/sub-' subjID '/roi'];
    for h=1:2
        for r=1:length(segNames)
            seedPath = [roiDir '/sub-' subjID roiSpaceStr '_desc-handDrawn' hemis{h} segNames{r} '_mask.dscalar.nii'];
            atlasMTLRestSurfConn(seedPath);
            disp(['Finished ' subjID ', ' segNames{r}]);
        end
    end
end
