with open("ReaderCompanion.xcodeproj/project.pbxproj", "r") as f:
    lines = f.readlines()

new_lines = []
for line in lines:
    if "fileRef = B6B5A3EF" in line and "isa = PBXBuildFile" not in line: continue
    if "fileRef = B6B5A3F0" in line and "isa = PBXBuildFile" not in line: continue
    if "fileRef = B6B5A3F1" in line and "isa = PBXBuildFile" not in line: continue
    if "fileRef = B6B5A3F2" in line and "isa = PBXBuildFile" not in line: continue
    if "fileRef = B6B5A3F3" in line and "isa = PBXBuildFile" not in line: continue
    if "fileRef = B6B5A3F4" in line and "isa = PBXBuildFile" not in line: continue
    new_lines.append(line)

with open("ReaderCompanion.xcodeproj/project.pbxproj", "w") as f:
    f.writelines(new_lines)
print("Cleaned up orphaned lines")
