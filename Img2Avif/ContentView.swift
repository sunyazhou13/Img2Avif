import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @StateObject private var converter = ImageConverter()
    
    var body: some View {
        VStack(spacing: 20) {
            // 标题
            Text("图片转 AVIF 工具")
                .font(.system(size: 24, weight: .bold))
            
            // 拖拽区域
            DropAreaView(converter: converter)
                .frame(height: 120)
                .background(Color.gray.opacity(0.1))
                .cornerRadius(12)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(style: StrokeStyle(lineWidth: 2, dash: [8]))
                        .foregroundColor(.gray)
                )
            
            // 路径选择
            PathSelectionView(converter: converter)
            
            // 选项设置
            OptionsView(converter: converter)
            
            // 进度显示
            ProgressSectionView(converter: converter)
            
            // 操作按钮
            ActionButtonsView(converter: converter)
            
            Spacer()
        }
        .padding(30)
    }
}

// MARK: - 拖拽区域
struct DropAreaView: View {
    @ObservedObject var converter: ImageConverter
    
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 40))
                .foregroundColor(.accentColor)
            
            Text("拖拽图片或文件夹到这里")
                .font(.headline)
            
            Text("支持 JPG, PNG, WebP, GIF, BMP, TIFF 格式")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            handleDrop(providers: providers)
            return true
        }
        .onTapGesture {
            converter.selectInputFolder()
        }
    }
    
    private func handleDrop(providers: [NSItemProvider]) {
        for provider in providers {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                if let data = item as? Data,
                   let url = URL(dataRepresentation: data, relativeTo: nil) {
                    DispatchQueue.main.async {
                        var isDirectory: ObjCBool = false
                        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) {
                            if isDirectory.boolValue {
                                converter.inputPath = url.path
                            } else if UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true {
                                converter.inputPath = url.deletingLastPathComponent().path
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - 路径选择
struct PathSelectionView: View {
    @ObservedObject var converter: ImageConverter
    
    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("输入路径:")
                    .frame(width: 70, alignment: .leading)
                TextField("选择包含图片的文件夹", text: $converter.inputPath)
                    .textFieldStyle(.roundedBorder)
                Button("选择...") {
                    converter.selectInputFolder()
                }
            }
            
            HStack {
                Text("输出路径:")
                    .frame(width: 70, alignment: .leading)
                TextField("选择输出文件夹", text: $converter.outputPath)
                    .textFieldStyle(.roundedBorder)
                Button("选择...") {
                    converter.selectOutputFolder()
                }
            }
        }
    }
}

// MARK: - 选项设置
struct OptionsView: View {
    @ObservedObject var converter: ImageConverter
    
    var body: some View {
        VStack(spacing: 16) {
            // 质量滑块
            HStack {
                Text("质量:")
                    .frame(width: 70, alignment: .leading)
                Slider(value: $converter.quality, in: 1...100, step: 1)
                    .frame(width: 200)
                Text("\(Int(converter.quality))%")
                    .frame(width: 40)
                Spacer()
            }
            
            // 复选框选项
            HStack(spacing: 30) {
                Toggle("保留目录结构", isOn: $converter.keepStructure)
                Toggle("转换后删除原文件", isOn: $converter.deleteOriginal)
                Spacer()
            }
        }
        .padding()
        .background(Color.gray.opacity(0.05))
        .cornerRadius(8)
    }
}

// MARK: - 进度显示
struct ProgressSectionView: View {
    @ObservedObject var converter: ImageConverter
    
    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text(converter.statusMessage)
                    .font(.subheadline)
                Spacer()
                if converter.totalFiles > 0 {
                    Text("\(converter.processedFiles) / \(converter.totalFiles)")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
            }
            
            ProgressView(value: converter.progress, total: 1.0)
                .progressViewStyle(.linear)
            
            if !converter.logMessages.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(converter.logMessages, id: \.self) { message in
                            Text(message)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(message.hasPrefix("✓") ? .green : 
                                               message.hasPrefix("✗") ? .red : .primary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 120)
                .padding(8)
                .background(Color.black.opacity(0.05))
                .cornerRadius(6)
            }
        }
    }
}

// MARK: - 操作按钮
struct ActionButtonsView: View {
    @ObservedObject var converter: ImageConverter
    
    var body: some View {
        HStack(spacing: 20) {
            Button(action: {
                converter.startConversion()
            }) {
                HStack {
                    Image(systemName: converter.isConverting ? "stop.fill" : "play.fill")
                    Text(converter.isConverting ? "停止" : "开始转换")
                }
                .frame(width: 120)
            }
            .buttonStyle(.borderedProminent)
            .disabled(converter.inputPath.isEmpty || converter.outputPath.isEmpty)
            .keyboardShortcut(.defaultAction)
            
            Button("打开输出文件夹") {
                converter.openOutputFolder()
            }
            .disabled(converter.outputPath.isEmpty || !FileManager.default.fileExists(atPath: converter.outputPath))
        }
        .padding(.top, 10)
    }
}

#Preview {
    ContentView()
}
