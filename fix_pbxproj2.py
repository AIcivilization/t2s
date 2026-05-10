import re

with open("ReaderCompanion.xcodeproj/project.pbxproj", "r") as f:
    text = f.read()

# Fix the broken lines
text = re.sub(r"\t\t lastKnownFileType = text; name = tokens\.txt;", "\t\tB6B5A3EF2FAD9A2F00C7EBEA /* tokens.txt */ = {isa = PBXFileReference; lastKnownFileType = text; name = tokens.txt;", text)
text = re.sub(r"\t\t lastKnownFileType = text; name = lexicon\.txt;", "\t\tB6B5A3F02FAD9A2F00C7EBEA /* lexicon.txt */ = {isa = PBXFileReference; lastKnownFileType = text; name = lexicon.txt;", text)
text = re.sub(r"\t\t lastKnownFileType = file; name = model\.onnx;", "\t\tB6B5A3F12FAD9A2F00C7EBEA /* model.onnx */ = {isa = PBXFileReference; lastKnownFileType = file; name = model.onnx;", text)
text = re.sub(r"\t\t lastKnownFileType = file; name = date\.fst;", "\t\tB6B5A3F22FAD9A2F00C7EBEA /* date.fst */ = {isa = PBXFileReference; lastKnownFileType = file; name = date.fst;", text)
text = re.sub(r"\t\t lastKnownFileType = file; name = number\.fst;", "\t\tB6B5A3F32FAD9A2F00C7EBEA /* number.fst */ = {isa = PBXFileReference; lastKnownFileType = file; name = number.fst;", text)
text = re.sub(r"\t\t lastKnownFileType = file; name = phone\.fst;", "\t\tB6B5A3F42FAD9A2F00C7EBEA /* phone.fst */ = {isa = PBXFileReference; lastKnownFileType = file; name = phone.fst;", text)

with open("ReaderCompanion.xcodeproj/project.pbxproj", "w") as f:
    f.write(text)
print("Fixed")
