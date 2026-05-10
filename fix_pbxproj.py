import re
import sys

with open("ReaderCompanion.xcodeproj/project.pbxproj", "r") as f:
    text = f.read()

# Define the old IDs
old_fr_ids = [
    "B6B5A3EF2FAD9A2F00C7EBEA", # tokens.txt
    "B6B5A3F02FAD9A2F00C7EBEA", # lexicon.txt
    "B6B5A3F12FAD9A2F00C7EBEA", # model.onnx
    "B6B5A3F22FAD9A2F00C7EBEA", # date.fst
    "B6B5A3F32FAD9A2F00C7EBEA", # number.fst
    "B6B5A3F42FAD9A2F00C7EBEA"  # phone.fst
]

# We need to find their corresponding PBXBuildFile IDs
build_file_regex = r"([A-F0-9]{24})\s+/\* .*? \*/ = \{isa = PBXBuildFile; fileRef = ([A-F0-9]{24}) /\* .*? \*/;"
matches = re.findall(build_file_regex, text)
old_bf_ids = [m[0] for m in matches if m[1] in old_fr_ids]

# Remove PBXBuildFile entries
for bf_id in old_bf_ids:
    text = re.sub(bf_id + r"\s+/\* .*? \*/ = \{isa = PBXBuildFile.*?;\n?", "", text)

# Remove PBXFileReference entries
for fr_id in old_fr_ids:
    text = re.sub(fr_id + r"\s+/\* .*? \*/ = \{isa = PBXFileReference.*?;\n?", "", text)

# Remove from PBXGroup children
for fr_id in old_fr_ids:
    text = re.sub(r"\s*" + fr_id + r"\s+/\* .*? \*/,\n?", "", text)

# Remove from PBXResourcesBuildPhase files
for bf_id in old_bf_ids:
    text = re.sub(r"\s*" + bf_id + r"\s+/\* .*? \*/,\n?", "", text)

# Add new folder reference for SherpaModels
new_fr_id = "AAAAAAAAAAAAA00000000001"
new_bf_id = "AAAAAAAAAAAAA00000000002"

# Insert PBXFileReference
fr_entry = "\t\t" + new_fr_id + " /* SherpaModels */ = {isa = PBXFileReference; lastKnownFileType = folder; path = ReaderCompanion/Resources/SherpaModels; sourceTree = \"<group>\"; };\n"
text = re.sub(r"(/\* End PBXFileReference section \*/)", fr_entry + r"\1", text)

# Insert PBXBuildFile
bf_entry = "\t\t" + new_bf_id + " /* SherpaModels in Resources */ = {isa = PBXBuildFile; fileRef = " + new_fr_id + " /* SherpaModels */; };\n"
text = re.sub(r"(/\* End PBXBuildFile section \*/)", bf_entry + r"\1", text)

# Insert into Resources group (B6B5A3EC2FAD9A2400C7EBEA is usually the main group or we can put it in the Resources group)
# Let's find a PBXGroup.
# Actually, the old group was B6B5A3E92FAD9A0C00C7EBEA /* SherpaModels */
# We should delete the old group and add the new file reference to its parent, or just reuse the parent.
# Wait, the old group was added somewhere. Let's find its ID.
group_regex = r"([A-F0-9]{24})\s+/\* SherpaModels \*/ = \{\s+isa = PBXGroup;.*?path = ReaderCompanion/Resources/SherpaModels;.*?sourceTree = \"<group>\";\s+\};"
group_match = re.search(group_regex, text, re.DOTALL)
if group_match:
    old_group_id = group_match.group(1)
    # Remove the old group definition
    text = text.replace(group_match.group(0), "")
    
    # In any other group's children where old_group_id was listed, replace with new_fr_id
    text = re.sub(old_group_id + r"\s+/\* SherpaModels \*/", new_fr_id + " /* SherpaModels */", text)
else:
    print("Could not find PBXGroup for SherpaModels.")
    # Just insert it into the main Resources PBXGroup
    # ...

# Insert into PBXResourcesBuildPhase
# Find PBXResourcesBuildPhase
res_phase_regex = r"(/\* Begin PBXResourcesBuildPhase section \*/.*?files = \(\n)"
text = re.sub(res_phase_regex, r"\1\t\t\t\t" + new_bf_id + " /* SherpaModels in Resources */,\n", text, flags=re.DOTALL)

with open("ReaderCompanion.xcodeproj/project.pbxproj", "w") as f:
    f.write(text)

print("Done patching project.pbxproj")
