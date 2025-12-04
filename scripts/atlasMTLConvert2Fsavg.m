%% Convert indivual atlas files in fsLR space to fsaverage space 

hemis = {'L', 'R'};
segNames = {'TP','PRC','ERC','PHC'};

studyDir = '/mnt/sml_share/HCP/derivatives/fpp';
groupDir = [studyDir '/group'];

for r=1 %:length(segNames)
    for h=1:2
        % Registration sphere path
        registerSpherePath = [groupDir '/fsaverage_surf/fs_' hemis{h} '-to-fs_LR_fsaverage.' ... 
            hemis{h} '_LR.spherical_std.164k_fs_' hemis{h} '.surf.gii'];
    
        % fsLR sphere path
        fsLRSpherePath = [groupDir '/fsaverage_surf/' hemis{h} '.sphere.32k_fs_LR.surf.gii'];

        % fsLR space parcellation 
        inputROIPath = [groupDir '/atlasMTL/space-fsLR_den-32k_desc-handDrawn' hemis{h} segNames{r} '_dseg.dlabel.nii'];

        % Separate CIFTI file into hemispheres
        outputROIPath{1} = [groupDir '/atlasMTL/space-fsLR_den-32k_desc-handDrawnCortex' hemis{1} segNames{r} '_dseg.label.gii'];
        outputROIPath{2} = [groupDir '/atlasMTL/space-fsLR_den-32k_desc-handDrawnCortex' hemis{2} segNames{r} '_dseg.label.gii'];

        fpp.wb.command('cifti-separate',inputROIPath,'COLUMN',[],['-label CORTEX_LEFT ' outputROIPath{1} ' -label CORTEX_RIGHT ' outputROIPath{2}]);

        % Output label.gii in fsaverage
        resampledROIPaths{1} = [groupDir '/atlasMTL/tmp_' hemis{1} segNames{r} '_fsavg.label.gii'];
        resampledROIPaths{2} = [groupDir '/atlasMTL/tmp_' hemis{2} segNames{r} '_fsavg.label.gii'];

        % Resampling from fsLR to fsaverage
        fpp.wb.command('label-resample', ...
            outputROIPath{h}, ...
            [fsLRSpherePath ' ' registerSpherePath ' BARYCENTRIC'], ...
            resampledROIPaths{h}, ...
            '-largest'); 

        % Recombine into a CIFTI dlabel.nii in fsaverage space
        outputFsavgCifti = [groupDir '/atlasMTL/space-fsaverage_den-164k_desc-handDrawn' hemis{h} segNames{r} '_dseg.dlabel.nii'];

        fpp.wb.command('cifti-create-label', [],[], outputFsavgCifti, ... 
            ['-left-label ' resampledROIPaths{1}], ...
            ['-right-label ' resampledROIPaths{2}]);

        disp(['Wrote ' hemis{h} segNames{r}]);
    
    end 
        % Delete temporary files
        delete(outputROIPath{:});
        delete(resampledROIPaths{:});
end

%% Resample complete atlas to fsaverage

studyDir = '/mnt/sml_share/HCP/derivatives';
groupDir = [studyDir '/fpp/group'];

% Original and output paths
MTL200LabelPath = [groupDir '/atlasMTL/space-fsLR_den-32k_desc-MTL200_dseg.dlabel.nii'];
fsavgOutputPath = fpp.bids.changeName(MTL200LabelPath,'space','fsaverage',[],[]);

% fsavg and fsLR sphere paths
fsavgSpherePath{1} = [groupDir '/fsaverage_surf/fs_L-to-fs_LR_fsaverage.L_LR.spherical_std.164k_fs_L.surf.gii'];
fsavgSpherePath{2} = [groupDir '/fsaverage_surf/fs_R-to-fs_LR_fsaverage.R_LR.spherical_std.164k_fs_R.surf.gii'];
fsLRSpherePath{1} = [groupDir '/fs_LR.32k.L.sphere.surf.gii'];
fsLRSpherePath{2} = [groupDir '/fs_LR.32k.R.sphere.surf.gii'];

% fsLR area paths
fsLRAreaPath{1} = [groupDir '/fs_LR.32k.L.pial.surf.gii'];
fsLRAreaPath{2} = [groupDir '/fs_LR.32k.R.pial.surf.gii'];

% Generate fsavg area path surf files
hemis = {'l','r'};
metricSides = {'left','right'};
for h=1:2
    areaPath{h} = [groupDir '/fsaverage_surf/' hemis{h} 'h.pial']; 
    fsavgAreaPath{h} = [groupDir '/fsaverage_surf/fsaverage.164k.' upper(hemis{h}) '.pial.surf.gii'];
    fpp.fs.mrisConvert(areaPath{h},fsavgAreaPath{h},[]);
end 

% Generate template path 
fsavgTemplatePath = [groupDir '/fsaverage_surf/space-fsaverage_den-164k_desc-Template.dscalar.nii'];
if ~exist(fsavgTemplatePath, "file")
    metricArg = cell(1,2);
    for h=1:2
        fsavgShape{h} = [groupDir '/fsaverage_surf/fsaverage.164k.' upper(hemis{h}) '.area.shape.gii']; % dummy metric files
        metricArg{h} = fullfile([' -' metricSides{h} '-metric ' fsavgShape{h}]);
        fpp.wb.command('surface-vertex-areas', fsavgAreaPath{h}, fsavgShape{h}); % Generate vertex areas
    end

    for h=1:2
        fpp.wb.command('cifti-create-dense-scalar',fsavgTemplatePath,metricArg{1},metricArg{2}); 
    end
    disp('Generated ' + string(fsavgTemplatePath));
end

fpp.wb.command('cifti-resample', MTL200LabelPath, ...
    ['COLUMN ' fsavgTemplatePath ' COLUMN ADAP_BARY_AREA TRILINEAR'], ...
    fsavgOutputPath, ...
    [' -surface-largest ' ...
     ' -left-spheres ' fsLRSpherePath{1} ' ' fsavgSpherePath{1} ...
     ' -left-area-surfs ' fsLRAreaPath{1} ' ' fsavgAreaPath{1} ...
     ' -right-spheres ' fsLRSpherePath{2} ' ' fsavgSpherePath{2} ...
     ' -right-area-surfs ' fsLRAreaPath{2} ' ' fsavgAreaPath{2}]);

if exist(fsavgOutputPath,'file')
    disp('Done');
end 

%% Resample probseg files in fsLR to fsaverage

studyDir = '/mnt/sml_share/HCP/derivatives';
groupDir = [studyDir '/fpp/group'];

segNames = {'TP','PRC','ERC','PHC'};

% fsavg and fsLR sphere paths
fsavgSpherePath{1} = [groupDir '/fsaverage_surf/fs_L-to-fs_LR_fsaverage.L_LR.spherical_std.164k_fs_L.surf.gii'];
fsavgSpherePath{2} = [groupDir '/fsaverage_surf/fs_R-to-fs_LR_fsaverage.R_LR.spherical_std.164k_fs_R.surf.gii'];
fsLRSpherePath{1} = [groupDir '/fs_LR.32k.L.sphere.surf.gii'];
fsLRSpherePath{2} = [groupDir '/fs_LR.32k.R.sphere.surf.gii'];

% fsLR area paths
fsLRAreaPath{1} = [groupDir '/fs_LR.32k.L.pial.surf.gii'];
fsLRAreaPath{2} = [groupDir '/fs_LR.32k.R.pial.surf.gii'];

% Generate fsavg area path surf files
hemis = {'l','r'};
metricSides = {'left','right'};
for h=1:2
    areaPath{h} = [groupDir '/fsaverage_surf/' hemis{h} 'h.pial']; 
    fsavgAreaPath{h} = [groupDir '/fsaverage_surf/fsaverage.164k.' upper(hemis{h}) '.pial.surf.gii'];
    fpp.fs.mrisConvert(areaPath{h},fsavgAreaPath{h},[]);
end 

% Generate template path 
fsavgTemplatePath = [groupDir '/fsaverage_surf/space-fsaverage_den-164k_desc-Template.dscalar.nii'];
if ~exist(fsavgTemplatePath, "file")
    metricArg = cell(1,2);
    for h=1:2
        fsavgShape{h} = [groupDir '/fsaverage_surf/fsaverage.164k.' upper(hemis{h}) '.area.shape.gii']; % dummy metric files
        metricArg{h} = fullfile([' -' metricSides{h} '-metric ' fsavgShape{h}]);
        fpp.wb.command('surface-vertex-areas', fsavgAreaPath{h}, fsavgShape{h}); % Generate vertex areas
    end

    for h=1:2
        fpp.wb.command('cifti-create-dense-scalar',fsavgTemplatePath,metricArg{1},metricArg{2}); 
    end
    disp('Generated ' + string(fsavgTemplatePath));
end

hemis = {'L', 'R'};
for r=1 %:length(segNames)
    for h=1:2
        % fsLR space parcellation 
        inputROIPath = [groupDir '/atlasMTL/space-fsLR_den-32k_desc-handDrawn' hemis{h} segNames{r} '_probseg.dscalar.nii'];
        fsavgOutputPath = fpp.bids.changeName(inputROIPath,{'space','den'},{'fsaverage','164k'},[],[]);

        fpp.wb.command('cifti-resample', inputROIPath, ...
            ['COLUMN ' fsavgTemplatePath ' COLUMN ADAP_BARY_AREA TRILINEAR'], ...
            fsavgOutputPath, ...
            [' -surface-largest ' ...
             ' -left-spheres ' fsLRSpherePath{1} ' ' fsavgSpherePath{1} ...
             ' -left-area-surfs ' fsLRAreaPath{1} ' ' fsavgAreaPath{1} ...
             ' -right-spheres ' fsLRSpherePath{2} ' ' fsavgSpherePath{2} ...
             ' -right-area-surfs ' fsLRAreaPath{2} ' ' fsavgAreaPath{2}]);
        
        if exist(fsavgOutputPath,'file')
            disp('Done');
        end 
    end 
end 

%% Convert fsaverage surface to GIFTI files to display MTL200 atlas on

hemis = {'lh','rh'};
Hemis = {'L', 'R'};
structures = {'CORTEX_LEFT','CORTEX_RIGHT'};
surfaces = {'white','pial'};

% Paths
studyDir = '/mnt/sml_share/HCP/derivatives/fpp';
surfDir = [studyDir '/group/fsaverage_surf'];
midthickPaths{1} = [surfDir '/sub-hcp100206_hemi-L_space-individual_den-native_midthickness.surf.gii'];
midthickPaths{2} = [surfDir '/sub-hcp100206_hemi-R_space-individual_den-native_midthickness.surf.gii'];
   
for h=1:2
    % White/pial surfaces
    for s=1:length(surfaces)
        inputPath = [surfDir '/' hemis{h} '.' surfaces{s}];
        outputPath = fpp.bids.changeName(midthickPaths{h},[],[],surfaces{s});
        fpp.util.convertToGii(inputPath,outputPath,structures{h}, [], []); 	
    end
end 

for h=1:2
    % Generate mid-thickness surface by averaging white/pial
    fpp.wb.command('surface-average',[],[],midthickPaths{h},['-surf ' fpp.bids.changeName(midthickPaths{h},[],[],'pial')...
        ' -surf ' fpp.bids.changeName(midthickPaths{h},[],[],'white')]);
    fpp.wb.command('set-structure',midthickPaths{h},structures{h},[],...
        '-surface-type ANATOMICAL -surface-secondary-type MIDTHICKNESS');
    % Generate inflated and very inflated surface, using HCP method
    [~,nVerts] = fpp.util.system(['wb_command -file-information ' midthickPaths{h} ...
         ' | grep ''Number of Vertices:'' | cut -f2 -d: | tr -d ''[:space:]''']);
    nVerts = str2num(strtrim(nVerts));
    nativeInflationScale = .75*nVerts/32492; % HCP fsLR 32k used 0.75. Scale this for native mesh density
    fpp.wb.command('surface-generate-inflated',midthickPaths{h},fpp.bids.changeName(midthickPaths{h},[],[],'inflated'),...
        fpp.bids.changeName(midthickPaths{h},[],[],'vinflated'),['-iterations-scale ' num2str(nativeInflationScale)]);
end

disp('Finished');
