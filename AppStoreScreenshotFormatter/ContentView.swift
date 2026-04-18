import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @State private var droppedFiles: [URL] = []
    @State private var processedImages: [ProcessedImage] = []
    @State private var outputFolder: URL?
    
    var body: some View {
        VStack(spacing: 20) {
            Text("App Store Screenshot Formatter")
                .font(.largeTitle)
                .fontWeight(.bold)
            
            Text("Drag screenshots here to format for App Store")
                .font(.body)
                .foregroundStyle(.secondary)
            
            HStack(spacing: 10) {
                if let folder = outputFolder {
                    Text("Output: \(folder.path)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    Text("Output: Not selected")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button("Choose Folder") {
                    selectOutputFolder()
                }
                .buttonStyle(.bordered)
            }
            
            ZStack {
                Rectangle()
                    .fill(Color.gray.opacity(0.1))
                    .overlay(
                        Rectangle()
                            .strokeBorder(
                                Color.accentColor,
                                style: droppedFiles.isEmpty ? StrokeStyle(lineWidth: 2, dash: [8]) : StrokeStyle(lineWidth: 2)
                            )
                    )
                
                if droppedFiles.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "arrow.down.doc")
                            .font(.system(size: 48))
                            .foregroundStyle(.secondary)
                        Text("Drop screenshots here")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    VStack(spacing: 10) {
                        Text("\(droppedFiles.count) screenshot(s)")
                            .font(.headline)
                        Button("Process") {
                            processScreenshots()
                        }
                        .buttonStyle(.borderedProminent)
                        Button("Clear") {
                            droppedFiles.removeAll()
                            processedImages.removeAll()
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
            .frame(minWidth: 400, minHeight: 300)
            .padding()
            .onDrop(of: [.image], isTargeted: nil) { providers in
                handleDrop(providers: providers)
                return true
            }
            
            if !processedImages.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Processed Images (\(processedImages.count))")
                        .font(.headline)
                    
                    if outputFolder == nil {
                        Text("Select an output folder to save")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Button("Save All to \(outputFolder!.lastPathComponent)") {
                            saveAllImages()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    
                    List(processedImages, id: \.url) { image in
                        HStack {
                            Image(nsImage: image.nsImage)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 60, height: 60)
                            VStack(alignment: .leading) {
                                Text(image.originalFilename)
                                    .font(.caption)
                                Text("\(Int(image.size.width)) × \(Int(image.size.height))")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Text(deviceTypeName(image.deviceType))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .listStyle(.plain)
                }
            }
        }
        .padding(40)
        .frame(width: 600, height: 700)
    }
    
    private func selectOutputFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        
        if panel.runModal() == .OK {
            outputFolder = panel.url
        }
    }
    
    private func handleDrop(providers: [NSItemProvider]) {
        print("handleDrop called with \(providers.count) providers")
        
        for (index, provider) in providers.enumerated() {
            print("Processing provider \(index)")
            
            provider.loadItem(forTypeIdentifier: UTType.image.identifier, options: nil) { item, error in
                if let error = error {
                    print("Error loading item: \(error)")
                    return
                }
                
                print("Item loaded: \(item != nil ? "non-nil" : "nil")")
                print("Item type: \(type(of: item))")
                
                var imageData: Data?
                var sourceURL: URL?
                var originalFilename: String = "screenshot_\(index).png"
                
                // Try to handle different types NSItemProvider might return
                if let url = item as? URL {
                    print("Item is URL: \(url)")
                    sourceURL = url
                    imageData = try? Data(contentsOf: url)
                    originalFilename = url.lastPathComponent
                } else if let data = item as? Data {
                    print("Item is Data")
                    imageData = data
                } else if let image = item as? NSImage {
                    print("Item is NSImage, size: \(image.size)")
                    if let tiffData = image.tiffRepresentation,
                       let bitmapRep = NSBitmapImageRep(data: tiffData),
                       let pngData = bitmapRep.representation(using: .png, properties: [:]) {
                        imageData = pngData
                    }
                }
                
                guard let data = imageData else {
                    print("Failed to get image data")
                    return
                }
                
                print("Image data size: \(data.count) bytes")
                
                let url = URL(fileURLWithPath: NSTemporaryDirectory())
                    .appendingPathComponent(originalFilename)
                
                try? data.write(to: url)
                print("Wrote to: \(url.path)")
                
                DispatchQueue.main.async {
                    print("Appending to droppedFiles")
                    droppedFiles.append(url)
                }
            }
        }
    }
    
    private func processScreenshots() {
        processedImages.removeAll()
        
        for fileURL in droppedFiles {
            guard let image = NSImage(contentsOf: fileURL) else { continue }
            
            let deviceType = detectDeviceType(from: image)
            let targetSize = targetSize(for: deviceType, originalSize: image.size)
            
            if let resized = resizeImage(image, to: targetSize) {
                processedImages.append(ProcessedImage(
                    url: fileURL,
                    nsImage: resized,
                    size: resized.size,
                    deviceType: deviceType,
                    originalFilename: fileURL.lastPathComponent
                ))
            }
        }
    }
    
    private func detectDeviceType(from image: NSImage) -> DeviceType {
        let size = image.size
        
        // iPhone 14 Pro Max: 1290 x 2796 (aspect ratio ~0.461)
        // iPad Air: 1640 x 2360 (aspect ratio ~0.695)
        
        let aspectRatio = size.width / size.height
        
        if aspectRatio > 0.45 && aspectRatio < 0.48 {
            return .iPhone14ProMax
        } else if aspectRatio > 0.68 && aspectRatio < 0.72 {
            return .iPadAir
        } else {
            return .unknown
        }
    }
    
    private func targetSize(for deviceType: DeviceType, originalSize: NSSize) -> NSSize {
        switch deviceType {
        case .iPhone14ProMax:
            return NSSize(width: 1320, height: 2868)
        case .iPadAir:
            return NSSize(width: 1640, height: 2360)
        case .unknown:
            return originalSize
        }
    }
    
    private func resizeImage(_ image: NSImage, to size: NSSize) -> NSImage? {
        print("resizeImage called - original size: \(image.size), target size: \(size)")
        
        let width = Int(size.width)
        let height = Int(size.height)
        
        guard let bitmapRep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return nil
        }
        
        bitmapRep.size = size
        
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmapRep)
        
        // Draw white background to remove alpha channel
        NSColor.white.setFill()
        NSRect(origin: .zero, size: size).fill()
        
        // Draw image scaled to target size
        image.draw(in: NSRect(origin: .zero, size: size),
                  from: NSRect(origin: .zero, size: image.size),
                  operation: .sourceOver,
                  fraction: 1.0)
        
        NSGraphicsContext.restoreGraphicsState()
        
        let resizedImage = NSImage(size: size)
        resizedImage.addRepresentation(bitmapRep)
        
        print("resizeImage result size: \(resizedImage.size), bitmap pixels: \(bitmapRep.pixelsWide)x\(bitmapRep.pixelsHigh)")
        return resizedImage
    }
    
    private func saveAllImages() {
        guard let folder = outputFolder else { return }
        
        print("Saving to folder: \(folder.path)")
        print("Folder exists: \(FileManager.default.fileExists(atPath: folder.path))")
        
        for processed in processedImages {
            let destinationURL = folder.appendingPathComponent(processed.originalFilename)
            
            print("Attempting to save to: \(destinationURL.path)")
            
            // Get the bitmap rep directly (preserves exact pixel dimensions)
            guard let bitmapRep = processed.nsImage.representations.first as? NSBitmapImageRep else {
                print("Failed to get bitmap representation")
                continue
            }
            
            print("Bitmap pixels: \(bitmapRep.pixelsWide)x\(bitmapRep.pixelsHigh)")
            
            guard let pngData = bitmapRep.representation(using: .png, properties: [.compressionFactor: 1.0]) else {
                print("Failed to convert image to PNG")
                continue
            }
            
            do {
                try pngData.write(to: destinationURL)
                print("Successfully saved to: \(destinationURL.path)")
                print("File exists after save: \(FileManager.default.fileExists(atPath: destinationURL.path))")
            } catch {
                print("Error saving to \(destinationURL.path): \(error)")
            }
        }
    }
    
    private func deviceTypeName(_ type: DeviceType) -> String {
        switch type {
        case .iPhone14ProMax:
            return "iPhone 14 Pro Max (1320 × 2868)"
        case .iPadAir:
            return "iPad Air (1640 × 2360)"
        case .unknown:
            return "Unknown device"
        }
    }
}

enum DeviceType {
    case iPhone14ProMax
    case iPadAir
    case unknown
}

struct ProcessedImage {
    let url: URL
    let nsImage: NSImage
    let size: NSSize
    let deviceType: DeviceType
    let originalFilename: String
}

#Preview {
    ContentView()
}
