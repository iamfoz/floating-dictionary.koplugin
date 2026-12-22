-- The commit this copy was made from, for "About". Git fills it in when it packs the
-- files (see .gitattributes): for tools/build_release.sh, and for the source files
-- that GitHub offers with each release. In a checkout it stays as it is, and "About"
-- shows no build.
return { commit = "$Format:%h$" }
