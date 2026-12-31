# Package index

## Create Brain Atlases

Turn a parcellation into a `ggseg_atlas` you can plot

- [`create_cerebellar_from_annotation()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cerebellar_from_annotation.md)
  **\[experimental\]** : Create cerebellar atlas from FreeSurfer
  annotation
- [`create_cerebellar_from_gifti()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cerebellar_from_gifti.md)
  **\[experimental\]** : Create cerebellar atlas from SUIT flatmap
- [`create_cerebellar_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cerebellar_from_volume.md)
  **\[experimental\]** : Create cerebellar atlas from volume
  segmentation
- [`create_cortical_from_annotation()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cortical_from_annotation.md)
  **\[maturing\]** : Create cortical atlas from FreeSurfer annotation
- [`create_cortical_from_cifti()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cortical_from_cifti.md)
  **\[experimental\]** : Create cortical atlas from a CIFTI file
- [`create_cortical_from_gifti()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cortical_from_gifti.md)
  **\[experimental\]** : Create cortical atlas from GIFTI annotation
  files
- [`create_cortical_from_labels()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cortical_from_labels.md)
  **\[experimental\]** : Create brain atlas from label files
- [`create_cortical_from_neuromaps()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cortical_from_neuromaps.md)
  **\[experimental\]** : Create cortical atlas from a neuromaps
  annotation
- [`create_hippocampal_from_gifti()`](https://ggsegverse.github.io/ggseg.extra/reference/create_hippocampal_from_gifti.md)
  **\[experimental\]** : Create hippocampal atlas from HippUnfold label
  files
- [`create_hippocampal_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_hippocampal_from_volume.md)
  **\[experimental\]** : Create hippocampal atlas from a labelled volume
- [`create_subcortical_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_subcortical_from_volume.md)
  **\[experimental\]** : Create brain atlas from subcortical
  segmentation
- [`create_tract_from_tractography()`](https://ggsegverse.github.io/ggseg.extra/reference/create_tract_from_tractography.md)
  **\[experimental\]** : Create brain atlas from white matter tracts
- [`create_tract_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_tract_from_volume.md)
  **\[experimental\]** : Create a white matter tract atlas from a label
  volume
- [`create_white_matter_atlas()`](https://ggsegverse.github.io/ggseg.extra/reference/create_white_matter_atlas.md)
  [`create_wm_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_white_matter_atlas.md)
  **\[experimental\]** : Create a white-matter atlas from a label volume
- [`create_wholebrain_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_wholebrain_from_volume.md)
  **\[experimental\]** : Create atlas from whole-brain volumetric
  parcellation

## Read Surface Meshes

Read a surface file into a mesh that records its own vertex space,
hemisphere and relationship to a standard space. Meshes are independent
of atlases: an atlas defines regions, a mesh is a surface to draw them
on, and the two meet only at the vertex space. Nothing here feeds the
atlas pipelines above.

- [`read_surface_mesh()`](https://ggsegverse.github.io/ggseg.extra/reference/read_surface_mesh.md)
  : Read a brain surface mesh

## Shape an Atlas’s Geometry

Simplify, smooth and grow a finished atlas’s 2D outlines. These run on
the returned atlas, not during the build, so retuning one is cheap.

- [`atlas_dilate()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_dilate.md)
  : Grow or shrink an atlas's regions
- [`atlas_polish()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_polish.md)
  **\[experimental\]** : Simplify and smooth an atlas against a vertex
  budget
- [`atlas_simplify()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_simplify.md)
  : Reduce an atlas's vertex count
- [`atlas_smooth()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_smooth.md)
  : Round off an atlas's voxel staircase
- [`atlas_view_best_regions()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_view_best_regions.md)
  : The regions each view shows better than any other view does
- [`atlas_view_region_counts()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_view_region_counts.md)
  : Count the drawn regions in each view
- [`atlas_view_remove_empty()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_view_remove_empty.md)
  : Drop the views that draw no region at all
- [`atlas_view_remove_redundant()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_view_remove_redundant.md)
  : Keep only the views that show some region better than any other
- [`atlas_view_remove_sparse()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_view_remove_sparse.md)
  : Drop the views a build left nearly empty
- [`count_vertices()`](https://ggsegverse.github.io/ggseg.extra/reference/count_vertices.md)
  : Count the vertices an atlas carries
- [`context_pattern()`](https://ggsegverse.github.io/ggseg.extra/reference/context_pattern.md)
  **\[experimental\]** : The label pattern that matches an atlas's
  backdrop

## Curate an Atlas

The `atlas_region_*` and `atlas_view_*` vocabulary lives in
ggseg.formats, which this package attaches. `?atlas-verbs` says where
each group is documented.

- [`atlas-verbs`](https://ggsegverse.github.io/ggseg.extra/reference/atlas-verbs.md)
  : Atlas manipulation verbs, from ggseg.formats

- [`migrate_atlas_names()`](https://ggsegverse.github.io/ggseg.extra/reference/migrate_atlas_names.md)
  **\[experimental\]** :

  Bring an atlas's `region` and `display` up to the current derivations

## Atlas Repository

Create and maintain a ggseg atlas package

- [`setup_atlas_repo()`](https://ggsegverse.github.io/ggseg.extra/reference/setup_atlas_repo.md)
  : Create a new ggseg atlas package

- [`atlas_hex_logo()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_hex_logo.md)
  : Render a hex logo for an atlas package

- [`use_atlas_github_actions()`](https://ggsegverse.github.io/ggseg.extra/reference/use_atlas_github_actions.md)
  : Add ggsegverse GitHub Actions workflows to a package

- [`ggseg_atlas_github_actions()`](https://ggsegverse.github.io/ggseg.extra/reference/ggseg_atlas_github_actions.md)
  :

  Workflows
  [`use_atlas_github_actions()`](https://ggsegverse.github.io/ggseg.extra/reference/use_atlas_github_actions.md)
  can write

- [`upgrade_atlas_package()`](https://ggsegverse.github.io/ggseg.extra/reference/upgrade_atlas_package.md)
  : Upgrade the atlases an atlas package ships

- [`sitrep()`](https://ggsegverse.github.io/ggseg.extra/reference/sitrep.md)
  : Report on the ggseg.extra setup

- [`clear_atlas_cache()`](https://ggsegverse.github.io/ggseg.extra/reference/clear_atlas_cache.md)
  **\[experimental\]** : Clear an atlas's build cache

## Lookup Tables

Read, write and build FreeSurfer-style colour lookup tables

- [`get_lut()`](https://ggsegverse.github.io/ggseg.extra/reference/get_lut.md)
  : Read LUT and add hex colours

- [`is_lut()`](https://ggsegverse.github.io/ggseg.extra/reference/is_lut.md)
  : Check if object is a LUT

- [`lut_add()`](https://ggsegverse.github.io/ggseg.extra/reference/lut_add.md)
  : Add rows to a FreeSurfer LUT

- [`lut_classify_anatomy()`](https://ggsegverse.github.io/ggseg.extra/reference/lut_classify_anatomy.md)
  : Classify lookup-table labels by the tissue they sit on

- [`lut_combine()`](https://ggsegverse.github.io/ggseg.extra/reference/lut_combine.md)
  : Combine FreeSurfer LUTs

- [`lut_generate_colors()`](https://ggsegverse.github.io/ggseg.extra/reference/lut_generate_colors.md)
  : Generate a palette for a colourless lookup table

- [`lut_types()`](https://ggsegverse.github.io/ggseg.extra/reference/lut_types.md)
  :

  The values a lookup table's `type` column may hold

- [`read_lut()`](https://ggsegverse.github.io/ggseg.extra/reference/read_lut.md)
  : Read FreeSurfer LUT

- [`write_lut()`](https://ggsegverse.github.io/ggseg.extra/reference/write_lut.md)
  : Write FreeSurfer LUT

## Subcortical Helpers

Compose slice views and anatomical context for subcortical atlases

- [`subcortical_views()`](https://ggsegverse.github.io/ggseg.extra/reference/subcortical_views.md)
  : Build subcortical slabs from a label bounding box

## Anatomical Coregistration

Align an atlas volume to a FreeSurfer subject for anatomical context

- [`coregister_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/coregister_volume.md)
  : Coregister an atlas volume to a FreeSurfer subject
- [`project_volume_anatomical()`](https://ggsegverse.github.io/ggseg.extra/reference/project_volume_anatomical.md)
  : Project atlas labels onto FreeSurfer anatomical context
- [`prepare_subcortical_anatomical()`](https://ggsegverse.github.io/ggseg.extra/reference/prepare_subcortical_anatomical.md)
  : Prepare an atlas for the subcortical pipeline with anatomical
  context
- [`prepare_subcortical_mni152()`](https://ggsegverse.github.io/ggseg.extra/reference/prepare_subcortical_mni152.md)
  : Embed MNI152 subcortical parcels in a FreeSurfer aseg for grey-brain
  context
- [`aseg_subcortical_idx()`](https://ggsegverse.github.io/ggseg.extra/reference/aseg_subcortical_idx.md)
  : Lumped aseg subcortical structures a parcellation typically
  subdivides

## Cerebellar Helpers

SUIT surfaces and MNI-to-SUIT transforms for cerebellar atlases

- [`suit_3d_path()`](https://ggsegverse.github.io/ggseg.extra/reference/suit_3d_path.md)
  : Path to bundled SUIT 3D cerebellar surface
- [`suit_deformation_field()`](https://ggsegverse.github.io/ggseg.extra/reference/suit_deformation_field.md)
  **\[experimental\]** : Path to the cached SUIT deformation field
- [`suit_fetch_deformation_field()`](https://ggsegverse.github.io/ggseg.extra/reference/suit_fetch_deformation_field.md)
  **\[experimental\]** : Download the SUIT deformation field into the
  cache
- [`suit_flatmap_path()`](https://ggsegverse.github.io/ggseg.extra/reference/suit_flatmap_path.md)
  : Path to bundled SUIT flatmap surface
- [`transform_mni_to_suit()`](https://ggsegverse.github.io/ggseg.extra/reference/transform_mni_to_suit.md)
  **\[experimental\]** : Transform a volume from MNI space to SUIT
  cerebellar space

## Hippocampal Helpers

The HippUnfold surfaces hippocampal atlases are drawn on: the unfolded
sheet, and the folded surface of each template a volume can be sampled
in.

- [`hippunfold_flatmap_path()`](https://ggsegverse.github.io/ggseg.extra/reference/hippunfold_flatmap_path.md)
  : Path to the bundled HippUnfold unfolded surface
- [`hippunfold_surface_path()`](https://ggsegverse.github.io/ggseg.extra/reference/hippunfold_surface_path.md)
  : Path to a bundled HippUnfold folded surface
- [`hippunfold_templates()`](https://ggsegverse.github.io/ggseg.extra/reference/hippunfold_templates.md)
  : Template spaces a hippocampal volume can be sampled in
- [`read_suit_parcellation()`](https://ggsegverse.github.io/ggseg.extra/reference/read_suit_parcellation.md)
  **\[experimental\]** : Read SUIT cerebellar parcellation from GIFTI

## Reading Parcellation Files

Read the formats the creation pipelines accept

- [`read_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/read_volume.md)
  : Read a neuroimaging volume
- [`read_annotation_data()`](https://ggsegverse.github.io/ggseg.extra/reference/read_annotation_data.md)
  : Read annotation data from files
- [`read_gifti_annotation()`](https://ggsegverse.github.io/ggseg.extra/reference/read_gifti_annotation.md)
  : Read GIFTI annotation files
- [`read_cifti_annotation()`](https://ggsegverse.github.io/ggseg.extra/reference/read_cifti_annotation.md)
  : Read CIFTI annotation file
- [`read_cifti_subcortical()`](https://ggsegverse.github.io/ggseg.extra/reference/read_cifti_subcortical.md)
  **\[experimental\]** : Extract subcortical labels from a CIFTI file
- [`read_neuromaps_annotation()`](https://ggsegverse.github.io/ggseg.extra/reference/read_neuromaps_annotation.md)
  : Read neuromaps annotation files
- [`read_neuromaps_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/read_neuromaps_volume.md)
  : Read neuromaps volume annotation via surface projection
- [`read_tractography()`](https://ggsegverse.github.io/ggseg.extra/reference/read_tractography.md)
  : Read tractography file

## Utilities

- [`mri_surf2surf_rereg()`](https://ggsegverse.github.io/ggseg.extra/reference/mri_surf2surf_rereg.md)
  : Re-register an annotation file

- [`label_to_region()`](https://ggsegverse.github.io/ggseg.extra/reference/label_to_region.md)
  :

  Derive an atlas `region` from a source name

- [`derive_display()`](https://ggsegverse.github.io/ggseg.extra/reference/derive_display.md)
  :

  Derive a human-readable `display` from a source name

- [`get_verbose()`](https://ggsegverse.github.io/ggseg.extra/reference/get_verbose.md)
  : Get verbose setting

- [`as_verbosity()`](https://ggsegverse.github.io/ggseg.extra/reference/as_verbosity.md)
  : Coerce a value to a verbosity level
