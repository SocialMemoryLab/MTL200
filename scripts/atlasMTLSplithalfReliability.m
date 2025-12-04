%% Script to compute split half reliability for MTL200 data

%% Nearest neighbors matching version 

studyDir = '/mnt/sml_share/HCP/derivatives'; 

subInfo = readtable('/mnt/sml_share/HCP/derivatives/fpp/group/HCP_demographic_copy.xlsx');
subAssignments = readtable('/mnt/sml_share/HCP/derivatives/fpp/group/ParticipantAssignments_copy.xlsx');
subAssignments.Subject = str2double(extractAfter(string(subAssignments.Subject), 7));

% Merge demographic data with parcellator data on participant ID
T = join(subAssignments, subInfo);
RA_vec = categorical(T.RA);
RA_vec = dummyvar(RA_vec);
gender_vec = categorical(T.Gender);
gender_vec = dummyvar(gender_vec);
age_vec = categorical(T.Age);
age_vec = dummyvar(age_vec);

T_vec = [T.Subject, RA_vec, gender_vec, age_vec];

group1 = [];
group2 = [];
while height(T_vec) >=2
    X = T_vec(2:end,2:end);
    Y = T_vec(1,2:end);
    Y_Idx = T_vec(1,1);
    [Idx,eD] = knnsearch(X,Y,'K',1,'Distance','euclidean');
    nnIdx = T_vec(Idx,1); % Need to ensure that it is not matching with itself

    nnIdx = T_vec(Idx + 1, 1); 

    % Display matches
    disp([string(nnIdx) 'matched with' string(Y_Idx)]);

    % Add nnIdx and Y to different tables
    group1 = [group1;nnIdx];
    group2 = [group2;Y_Idx];

    % Remove those 2 rows from the original table
    T_vec = T_vec(~(T_vec(:,1) == nnIdx | T_vec(:,1) == Y_Idx), :);

end
group1 = table(group1);
group2 = table(group2);

writetable(group1, [studyDir '/fpp/group/group1_knn_splithalf.csv']);
disp('Wrote table for group1');
writetable(group2, [studyDir '/fpp/group/group2_knn_splithalf.csv']);
disp('Wrote table for group2');

%% Generate probability map of continuous MTL region in each half 

studyDir = '/mnt/sml_share/HCP/derivatives'; 

% Define subject list 
T_group1 = readtable([studyDir '/fpp/group/group1_knn_splithalf.csv']);
group{1} = table2cell(T_group1);
T_group2 = readtable([studyDir '/fpp/group/group2_knn_splithalf.csv']);
group{2} = table2cell(T_group2);

hemis = {'L', 'R'};
segNames = {'TP','PRC','ERC','PHC'};
 
for g=1:2
    for s=1:length(group{g})
        subjID = num2str(group{g}{s});
        roiDir = [studyDir '/phase1/sub-hcp' subjID '/roi'];  
        groupDir = [studyDir '/fpp/group/atlasMTL/splithalf' num2str(g)];
        outputDir = [groupDir '/sub-hcp' subjID];
        if ~exist(outputDir,'dir'), mkdir(outputDir); end
    
        for h=1:2
            outputPath = [outputDir '/sub-hcp' subjID '_space-fsLR_den-32k_desc-' hemis{h} 'MTL_mask.dscalar.nii'];
            roiPath = [roiDir '/sub-hcp' subjID '_space-fsLR_den-32k_desc-handDrawn'];

            TPPath = [roiPath hemis{h} 'TP_mask.dscalar.nii'];
            PRCPath = [roiPath hemis{h} 'PRC_mask.dscalar.nii'];
            ERCPath = [roiPath hemis{h} 'ERC_mask.dscalar.nii'];
            PHCPath = [roiPath hemis{h} 'PHC_mask.dscalar.nii'];
    
            fpp.wb.command('cifti-math','a+b+c+d',[],outputPath,['-var a ' TPPath ' -var b ' PRCPath ' -var c ' ERCPath ' -var d ' PHCPath]);
            disp(['Combined MTL mask for subject ' subjID]);
        end
    end

    % Generate probability maps for continuous regions for each half
    surfacePaths = cell(1, 2);
    for h=1:2
        outputPath = [groupDir '/splithalf' num2str(g) '_space-fsLR_den-32k_desc-' hemis{h} 'MTL_probseg.dscalar.nii'];
        outputPathSm = [groupDir '/splithalf' num2str(g) '_space-fsLR_den-32k_desc-' hemis{h} 'MTLSm' int2str(fwhmSm) '_probseg.dscalar.nii']; 
    
        % Sum ROIs across subjects to define probability map
        mathString = '(';
        varString = '';
        
        for s=1:length(group{g})
            subjID = num2str(group{g}{s});
            inputDir = [groupDir '/sub-hcp' subjID];
            inputPath = [inputDir '/sub-hcp' subjID '_space-fsLR_den-32k_desc-' hemis{h} 'MTL_mask.dscalar.nii'];
    
            if s==1
                mathString = [mathString 'r' int2str(s)];
            else
                mathString = [mathString ' + r' int2str(s)];
            end
            varString = [varString ' -var r' int2str(s) ' ' inputPath];
            disp(['Read ' subjID ', ' hemis{h}]);
        end 
        mathString = [mathString ')/' int2str(length(group{g}))];
        fpp.wb.command('cifti-math',mathString,[],outputPath,varString);

        disp(['Wrote ' hemis{h} ' MTL']);
    end
end

%% OPTIONAL: Smooth probmap

for s=1:length(subjects)
    for h=1:2
    % Smooth probmap, using hcp103515 midthickness surface
        fwhmSm = 3;   % Gradient smoothing kernel FWHM in mm 
        sigmaSm = fwhmSm/2.355; % Standard deviation of Gaussian kernel
        anatDir = [studyDir '/fpp/sub-hcp100206/anat'];
    
        % Store the paths for each hemisphere separately
        leftHemiPath = [anatDir '/' fpp.bids.changeName('',{'sub','hemi','space','den'},...
            {'hcp100206', 'L','individual','32k'},'midthickness','.surf.gii')];
        rightHemiPath = [anatDir '/' fpp.bids.changeName('', {'sub','hemi','space','den'}, ...
        {'hcp100206', 'R', 'individual', '32k'}, 'midthickness', '.surf.gii')];
    
        % For smoothing, pass the correct surface file paths for both hemispheres
        fpp.wb.command('cifti-smoothing',outputPath,[num2str(sigmaSm) ' '...
           num2str(sigmaSm) ' COLUMN'],outputPathSm,['-left-surface '...
           leftHemiPath ' -right-surface ' rightHemiPath]);
    end 
end 

%% Generate probabilistic atlas for MTL subregions in each half
for g=1:2
    for h=1:2
        for r=1:length(segNames)
            groupDir = [studyDir '/fpp/group/atlasMTL/splithalf' num2str(g)];
            
            outputPath = [groupDir '/splithalf' num2str(g) '_space-fsLR_den-32k_desc-' hemis{h} segNames{r} '_probseg.dscalar.nii'];
            outputPathSm = [groupDir '/splithalf' num2str(g) '_space-fsLR_den-32k_desc-' hemis{h} segNames{r} 'Sm' int2str(fwhmSm) '_probseg.dscalar.nii'];
            outputPathThr = [groupDir '/splithalf' num2str(g) '_space-fsLR_den-32k_desc-' hemis{h} segNames{r} 'Thr_mask.dscalar.nii'];
        
            % Sum ROIs across subjects to define probability map
            mathString = '(';
            varString = '';
            for s=1:length(group{g})
                subjID = ['hcp', num2str(group{g}{s})];
                roiDir = [studyDir '/phase1/sub-' subjID '/roi'];
                inputPath = [roiDir '/sub-' subjID '_space-fsLR_den-32k_desc-handDrawn' hemis{h} segNames{r} '_mask.dscalar.nii'];
        
                if s==1
                    mathString = [mathString 'r' int2str(s)];
                else
                    mathString = [mathString ' + r' int2str(s)];
                end
                varString = [varString ' -var r' int2str(s) ' ' inputPath];
            end
            mathString = [mathString ')/' int2str(length(group{g}))];
            fpp.wb.command('cifti-math',mathString,[],outputPath,varString);
            disp(['Wrote group ' num2str(g) ' ' hemis{h} segNames{r}]);
            
        end
    end 
end

%% OPTIONAL: Smooth split half probmaps

for s=1:length(subjects)
    for h=1:2
        % Smooth probmap, using hcp100206 midthickness surface
        anatDir = [studyDir '/fpp/sub-hcp100206/anat'];
        surfacePaths{h} = [anatDir '/' fpp.bids.changeName('',{'sub','hemi','space','den'},...
            {'hcp100206',hemis{h},'individual','32k'},'midthickness','.surf.gii')];
        
        fpp.wb.command('cifti-smoothing',outputPath,[num2str(sigmaSm) ' '...
            num2str(sigmaSm) ' COLUMN'],outputPathSm,['-left-surface '...
            surfacePaths{1} ' -right-surface ' surfacePaths{2}]);
    end 
end 

%% Threshold continuous region based on average number of labeled coordinates in each half

studyDir = '/mnt/sml_share/HCP/derivatives'; 

% Define subject list 
T_group1 = readtable([studyDir '/fpp/group/group1_knn_splithalf.csv']);
group{1} = table2cell(T_group1);
T_group2 = readtable([studyDir '/fpp/group/group2_knn_splithalf.csv']);
group{2} = table2cell(T_group2);

hemis = {'L', 'R'};

vertexCounts = [];
for g=1:2
    for s=1:length(group{g})
        groupDir = [studyDir '/fpp/group/atlasMTL/splithalf' num2str(g)];
        subjID = ['hcp' num2str(group{g}{s})];
        for h=1:2
            MTLRoiPath = [groupDir '/sub-' subjID '/sub-' subjID '_space-fsLR_den-32k_desc-' hemis{h} 'MTL_mask.dscalar.nii'];
            numVertices = fpp.wb.command('-cifti-stats',MTLRoiPath,'-reduce SUM');
            numVertices = str2double(numVertices);
            vertexCounts = [vertexCounts, numVertices];
        end
    end

    totalMean = mean(vertexCounts);

    thresh = 0.05:0.05:1; 
    for h=1:2
        probsegMTLPath = [groupDir '/splithalf' num2str(g) '_space-fsLR_den-32k_desc-' hemis{h} 'MTL_probseg.dscalar.nii'];
        probsegMTLMat = fpp.util.readDataMatrix(probsegMTLPath);
        
        for i = 1:length(thresh)
            numVertices(i) = sum(probsegMTLMat > thresh(i));  

            if numVertices(i) <= totalMean
                probThresh = thresh(i);
                disp(probThresh)  
                break  
            else
                continue  
            end
        end
       
        outputPath = [groupDir '/splithalf' num2str(g) '_space-fsLR_den-32k_desc-' hemis{h} 'MTL_probseg.dscalar.nii']; 
        outputPathThr = [groupDir '/splithalf' num2str(g) '_space-fsLR_den-32k_desc-' hemis{h} 'MTLThr_mask.dscalar.nii'];

        mathString = ['h > ' num2str(probThresh)];
        varString = [' -var h ' outputPath];
        fpp.wb.command('cifti-math',mathString,[],outputPathThr,varString);
        disp(['Wrote ' hemis{h} ' MTL']);

        % Convert to dlabel file
        tmpLUTPath = [studyDir '/tmpLUT.txt']; 
        fid = fopen(tmpLUTPath,'w');
        fprintf(fid,'%s\n',hemis{h}); 
        fprintf(fid,'%d %d %d %d %d\n',[1 0 0 255 255]); 
        fclose(fid);

        labelOutputPath = [groupDir '/splithalf' num2str(g) '_space-fsLR_den-32k_desc-' hemis{h} 'MTLThr_dseg.dlabel.nii'];
        fpp.wb.command('cifti-label-import',outputPathThr,tmpLUTPath,labelOutputPath);
        disp(['Converted to dlabel file: ' hemis{h} 'MTL']);

        delete(tmpLUTPath);
    end 
end

%% Generate label files for each MTL subregion within each half

studyDir = '/mnt/sml_share/HCP/derivatives'; 

hemis = {'L', 'R'};
segNames = {'TP','PRC','ERC', 'PHC'};
segColors = {[0 114 188], [216 82 24], [237 177 31], [119 172 47]};

for g=1:2
    for h=1:2
        groupDir = [studyDir '/fpp/group/atlasMTL/splithalf' num2str(g)];
        ThrMTLPath = [groupDir '/splithalf' num2str(g) '_space-fsLR_den-32k_desc-' hemis{h} 'MTLThr_dseg.dlabel.nii'];
        [ThrMTLMat, hdr] = fpp.util.readDataMatrix(ThrMTLPath);

        % Add columns for each subregions and load probseg files into those columns
        for r=1:length(segNames)
            probsegPath = [groupDir '/splithalf' num2str(g) '_space-fsLR_den-32k_desc-' hemis{h} segNames{r} '_probseg.dscalar.nii'];
            ThrMTLMat(:,r+1) = fpp.util.readDataMatrix(probsegPath);
        end 
        % Find indices of value = 0
        zeroIdx = find(~ThrMTLMat(:,1));
    
        % Replace greatest value across regions with 1 and change the others to 0
        for row = 1:size(ThrMTLMat, 1)
            if ~ismember(row, zeroIdx)
                [~, maxIdx] = max(ThrMTLMat(row, 2:5), [], 2);
                ThrMTLMat(row, 2:5) = 0;
                ThrMTLMat(row, maxIdx + 1) = 1;
            else
                ThrMTLMat(row, 2:5) = 0;
            end 
        end 
    
        % Extract the columns corresponding to each subregion and write a new
        % dlabel file 
        for r=1:length(segNames)
            roiVec = ThrMTLMat(:,r+1);
            outputPath = [groupDir '/splithalf' num2str(g) '_space-fsLR_den-32k_desc-' hemis{h} segNames{r} '_dseg.dlabel.nii'];
            fpp.util.writeDataMatrix(roiVec, hdr, outputPath);
    
            % Import consistent color labels
            MTL_LUTPath = [studyDir '/MTLColors_LUT.txt']; 
            fid = fopen(MTL_LUTPath,'w');
            fprintf(fid,'%s\n',segNames{r}); 
            fprintf(fid,'%d %d %d %d %d\n',[1 segColors{r} 255]); 
            fclose(fid);
    
            fpp.wb.command('-cifti-label-import', outputPath, MTL_LUTPath, outputPath);
    
            disp(['Wrote ' hemis{h} segNames{r}]);
        end 
    end 
end  

%% Compute Dice coefficient

% Initialize the matrix to store Dice coefficients
diceMatrix = zeros(4,2);

% Define group directories
group1Dir = [studyDir '/fpp/group/atlasMTL/splithalf1'];
group2Dir = [studyDir '/fpp/group/atlasMTL/splithalf2'];

for h=1:2
    for r=1:length(segNames)
    group1Path = [group1Dir '/splithalf1_space-fsLR_den-32k_desc-' hemis{h} segNames{r} '_dseg.dlabel.nii'];
    group2Path = [group2Dir '/splithalf2_space-fsLR_den-32k_desc-' hemis{h} segNames{r} '_dseg.dlabel.nii'];

    % Read the data matrices
    group1BW = logical(fpp.util.readDataMatrix(group1Path));
    group2BW = logical(fpp.util.readDataMatrix(group2Path));

    % Compute the Dice coefficient
    similarity = dice(group1BW, group2BW); 
    diceMatrix(h) = similarity;
    disp(['Dice coefficient for ' hemis{h} segNames{r} ': ' num2str(similarity)]);
    end 
end 


%% Compute correlations between probseg scalar files across halves

studyDir = '/mnt/sml_share/HCP/derivatives'; 

hemis = {'L', 'R'};
segNames = {'TP','PRC','ERC','PHC'}; 

group1Dir = [studyDir '/fpp/group/atlasMTL/splithalf1'];
group2Dir = [studyDir '/fpp/group/atlasMTL/splithalf2'];

corrMat = zeros(4,2);
counter = 0;

for h=1:2
    for r=1:length(segNames)
        group1Path = [group1Dir '/splithalf1_space-fsLR_den-32k_desc-' hemis{h} segNames{r} '_probseg.dscalar.nii'];
        group2Path = [group2Dir '/splithalf2_space-fsLR_den-32k_desc-' hemis{h} segNames{r} '_probseg.dscalar.nii'];
        
        group1Mat = fpp.util.readDataMatrix(group1Path);
        group2Mat = fpp.util.readDataMatrix(group2Path);
        
        % Remove values = 0
        group1Mat(group1Mat==0) = NaN;
        group2Mat(group2Mat==0) = NaN;

        % Compute correlation and add to corrMat
        corrVal = corr(group1Mat, group2Mat, 'rows','pairwise');
        corrMat(r, h) = corrVal;

        disp(['Correlation coefficient for ' hemis{h} segNames{r} ': ' num2str(corrVal)]);
    end
end 

% Convert to table
corrTable = array2table(corrMat, 'RowNames', segNames, 'VariableNames', hemis);
