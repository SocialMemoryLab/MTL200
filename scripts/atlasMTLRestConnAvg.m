%% Script to compute average rsFC using MTL200 seeds

studyDir = '/mnt/sml_share/HCP/derivatives';
atlasDir = [studyDir '/fpp/group/atlasMTL'];

subjList = dir([studyDir '/phase1/sub-*']);
subjListNames = {subjList.name};
subjects = cell(length(subjListNames),1);
for f = 1:length(subjListNames)
    subjectID = subjListNames{f}(5:end); 
    subjects{f} = subjectID;
end
subjects = subjects(1:end)';

missingSubs = {'hcp203721', 'hcp207628', 'hcp650746', 'hcp689470'};
subjects = setdiff(subjects,missingSubs);

segNames = {'LTP','LPRC','LERC','LPHC','RTP','RPRC','RERC','RPHC'};

for r=1:length(segNames)
    files = {};
    for s=1:length(subjects)
        subjID = subjects{s};
        files(cellfun(@isempty,files)) = [];
        funcDir = [studyDir '/fpp/sub-' subjID '/func/sub-' subjID '_task-rest_space-fsLR_res-2_den-32k_funcconn'];

        file = [funcDir '/sub-' subjID '_task-rest_space-fsLR_res-2_den-32k_desc-fixdenoisedSeedhandDrawn' segNames{r} '_rstat.dscalar.nii'];
        files{end + 1} = file;
        
        %files = cellfun(@char, files, 'UniformOutput', false);
    end
 
    disp("Getting all data for " + segNames{r});
    try
        allData = cellfun(@fpp.util.readDataMatrix, files, 'UniformOutput', false);
    catch
        disp(['Problem using readDataMatrix for subject ', subjID])
    end 

    disp("Converting into 3D array for " + segNames{r});
    data3D = cat(3, allData{:});

    disp("Calculating mean for " + segNames{r})
    meandata = mean(data3D,3);
    [temp,hdr] = fpp.util.readDataMatrix(files{1});

    disp("Writing output for " + segNames{r});
    outputPath = [atlasDir '/task-rest_space-fsLR_den-32k_desc-handDrawn' segNames{r} '_avgrstat.dscalar.nii'];
    fpp.util.writeDataMatrix(meandata,hdr,outputPath)
end
