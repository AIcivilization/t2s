with open("ReaderCompanion.xcodeproj/project.pbxproj", "r") as f:
    text = f.read()

import re

# Add the old IDs back to Resources group children array
res_group_regex = r"(AA0000000000000000000510 /\* Resources \*/ = \{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = \(\n)"

children_to_add = """\t\t\t\tB6B5A3EF2FAD9A2F00C7EBEA /* tokens.txt */,
\t\t\t\tB6B5A3F02FAD9A2F00C7EBEA /* lexicon.txt */,
\t\t\t\tB6B5A3F12FAD9A2F00C7EBEA /* model.onnx */,
\t\t\t\tB6B5A3F22FAD9A2F00C7EBEA /* date.fst */,
\t\t\t\tB6B5A3F32FAD9A2F00C7EBEA /* number.fst */,
\t\t\t\tB6B5A3F42FAD9A2F00C7EBEA /* phone.fst */,
"""

text = re.sub(res_group_regex, r"\1" + children_to_add, text)

with open("ReaderCompanion.xcodeproj/project.pbxproj", "w") as f:
    f.write(text)
print("Restored orphaned file references to Resources group")
