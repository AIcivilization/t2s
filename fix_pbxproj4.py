with open("ReaderCompanion.xcodeproj/project.pbxproj", "r") as f:
    text = f.read()

# Add to Resources group
import re
res_group_regex = r"(AA0000000000000000000510 /\* Resources \*/ = \{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = \(\n)"
text = re.sub(res_group_regex, r"\1\t\t\t\tAAAAAAAAAAAAA00000000001 /* SherpaModels */,\n", text)

# Fix the trailing parenthesis
text = text.replace("Resources */,\t\t\t);", "Resources */,\n\t\t\t);")

with open("ReaderCompanion.xcodeproj/project.pbxproj", "w") as f:
    f.write(text)
print("Added to group")
