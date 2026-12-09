import UIKit
import AVFoundation
import Speech

struct ChatMessage {
    let text: String
    let isUser: Bool
    let image: UIImage?
}

class ChatViewController: UIViewController,
                          UITableViewDataSource,
                          UITableViewDelegate,
                          UIImagePickerControllerDelegate,
                          UINavigationControllerDelegate,
                          SFSpeechRecognizerDelegate {

    private var messages: [ChatMessage] = []
    private let tableView = UITableView()
    private let inputBar = UIView()
    private let textField = UITextField()
    private let photoButton = UIButton(type: .system)
    private let micButton = UIButton(type: .system)
    private let sendButton = UIButton(type: .system)
    private let imagePreviewContainer = UIView()
    private let imagePreviewView = UIImageView()
    private let removeImageButton = UIButton(type: .system)

    private var bottomConstraint: NSLayoutConstraint!
    private var previewHeightConstraint: NSLayoutConstraint!
    private var selectedImage: UIImage?

    private let speechSynthesizer = AVSpeechSynthesizer()
    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "es-AR"))
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let audioEngine = AVAudioEngine()
    private var isRecording = false

    private var speakReplies: Bool {
        get { UserDefaults.standard.object(forKey: "gemenis_tts") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "gemenis_tts") }
    }

    private var apiKey: String {
        get { UserDefaults.standard.string(forKey: "gemini_api_key") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "gemini_api_key") }
    }

    private let bgDark = UIColor(red: 0.075, green: 0.075, blue: 0.08, alpha: 1.0)
    private let cardDark = UIColor(red: 0.13, green: 0.135, blue: 0.15, alpha: 1.0)
    private let accentBlue = UIColor(red: 0.28, green: 0.52, blue: 0.96, alpha: 1.0)

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "✦ Gemenis"
        view.backgroundColor = bgDark

        setupNavBar()
        setupUI()
        setupKeyboardObservers()
        requestPermissions()

        if apiKey.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self.promptApiKey()
            }
        } else {
            addWelcomeMessage()
        }
    }

    private func addWelcomeMessage() {
        if messages.isEmpty {
            messages.append(ChatMessage(
                text: "¡Hola! Soy Gemenis en tu iPhone 6. Escríbeme, mándame una foto o toca el micrófono para hablar.",
                isUser: false,
                image: nil
            ))
            tableView.reloadData()
        }
    }

    private func setupNavBar() {
        let keyBtn = UIBarButtonItem(title: "API Key", style: .plain, target: self, action: #selector(promptApiKey))
        let ttsBtn = UIBarButtonItem(title: speakReplies ? "Voz: ON" : "Voz: OFF", style: .plain, target: self, action: #selector(toggleTTS(_:)))
        navigationItem.rightBarButtonItems = [keyBtn, ttsBtn]
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Nuevo", style: .plain, target: self, action: #selector(clearChat))
    }

    @objc private func toggleTTS(_ sender: UIBarButtonItem) {
        speakReplies.toggle()
        sender.title = speakReplies ? "Voz: ON" : "Voz: OFF"
        if !speakReplies && speechSynthesizer.isSpeaking {
            speechSynthesizer.stopSpeaking(at: .immediate)
        }
    }

    private func setupUI() {
        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.backgroundColor = bgDark
        tableView.dataSource = self
        tableView.delegate = self
        tableView.separatorStyle = .none
        tableView.keyboardDismissMode = .interactive
        tableView.contentInset = UIEdgeInsets(top: 10, left: 0, bottom: 10, right: 0)
        tableView.register(GemenisBubbleCell.self, forCellReuseIdentifier: "GemenisBubbleCell")
        view.addSubview(tableView)

        imagePreviewContainer.translatesAutoresizingMaskIntoConstraints = false
        imagePreviewContainer.backgroundColor = cardDark
        imagePreviewContainer.clipsToBounds = true
        view.addSubview(imagePreviewContainer)

        imagePreviewView.translatesAutoresizingMaskIntoConstraints = false
        imagePreviewView.contentMode = .scaleAspectFill
        imagePreviewView.layer.cornerRadius = 10
        imagePreviewView.clipsToBounds = true
        imagePreviewContainer.addSubview(imagePreviewView)

        removeImageButton.translatesAutoresizingMaskIntoConstraints = false
        removeImageButton.setTitle("✕", for: .normal)
        removeImageButton.setTitleColor(.white, for: .normal)
        removeImageButton.backgroundColor = UIColor.black.withAlphaComponent(0.7)
        removeImageButton.layer.cornerRadius = 11
        removeImageButton.titleLabel?.font = .boldSystemFont(ofSize: 12)
        removeImageButton.addTarget(self, action: #selector(clearSelectedImage), for: .touchUpInside)
        imagePreviewContainer.addSubview(removeImageButton)

        inputBar.translatesAutoresizingMaskIntoConstraints = false
        inputBar.backgroundColor = bgDark
        view.addSubview(inputBar)

        let pillView = UIView()
        pillView.translatesAutoresizingMaskIntoConstraints = false
        pillView.backgroundColor = cardDark
        pillView.layer.cornerRadius = 22
        pillView.layer.borderWidth = 1
        pillView.layer.borderColor = UIColor(white: 0.25, alpha: 1.0).cgColor
        inputBar.addSubview(pillView)

        photoButton.translatesAutoresizingMaskIntoConstraints = false
        photoButton.setTitle("📷", for: .normal)
        photoButton.titleLabel?.font = .systemFont(ofSize: 19)
        photoButton.addTarget(self, action: #selector(pickImageSource), for: .touchUpInside)
        pillView.addSubview(photoButton)

        textField.translatesAutoresizingMaskIntoConstraints = false
        textField.textColor = .white
        textField.tintColor = accentBlue
        textField.font = .systemFont(ofSize: 15)
        textField.attributedPlaceholder = NSAttributedString(
            string: "Pregunta a Gemenis...",
            attributes: [.foregroundColor: UIColor(white: 0.55, alpha: 1.0)]
        )
        pillView.addSubview(textField)

        micButton.translatesAutoresizingMaskIntoConstraints = false
        micButton.setTitle("🎙️", for: .normal)
        micButton.titleLabel?.font = .systemFont(ofSize: 19)
        micButton.addTarget(self, action: #selector(toggleRecording), for: .touchUpInside)
        pillView.addSubview(micButton)

        sendButton.translatesAutoresizingMaskIntoConstraints = false
        sendButton.setTitle("➤", for: .normal)
        sendButton.setTitleColor(.white, for: .normal)
        sendButton.backgroundColor = accentBlue
        sendButton.layer.cornerRadius = 16
        sendButton.titleLabel?.font = .boldSystemFont(ofSize: 15)
        sendButton.addTarget(self, action: #selector(sendMessage), for: .touchUpInside)
        pillView.addSubview(sendButton)

        bottomConstraint = inputBar.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)
        previewHeightConstraint = imagePreviewContainer.heightAnchor.constraint(equalToConstant: 0)

        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: imagePreviewContainer.topAnchor),

            imagePreviewContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            imagePreviewContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            imagePreviewContainer.bottomAnchor.constraint(equalTo: inputBar.topAnchor),
            previewHeightConstraint,

            imagePreviewView.leadingAnchor.constraint(equalTo: imagePreviewContainer.leadingAnchor, constant: 16),
            imagePreviewView.centerYAnchor.constraint(equalTo: imagePreviewContainer.centerYAnchor),
            imagePreviewView.widthAnchor.constraint(equalToConstant: 64),
            imagePreviewView.heightAnchor.constraint(equalToConstant: 64),

            removeImageButton.topAnchor.constraint(equalTo: imagePreviewView.topAnchor, constant: -4),
            removeImageButton.trailingAnchor.constraint(equalTo: imagePreviewView.trailingAnchor, constant: 4),
            removeImageButton.widthAnchor.constraint(equalToConstant: 22),
            removeImageButton.heightAnchor.constraint(equalToConstant: 22),

            inputBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            inputBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bottomConstraint,
            inputBar.heightAnchor.constraint(equalToConstant: 60),

            pillView.leadingAnchor.constraint(equalTo: inputBar.leadingAnchor, constant: 10),
            pillView.trailingAnchor.constraint(equalTo: inputBar.trailingAnchor, constant: -10),
            pillView.centerYAnchor.constraint(equalTo: inputBar.centerYAnchor),
            pillView.heightAnchor.constraint(equalToConstant: 44),

            photoButton.leadingAnchor.constraint(equalTo: pillView.leadingAnchor, constant: 8),
            photoButton.centerYAnchor.constraint(equalTo: pillView.centerYAnchor),
            photoButton.widthAnchor.constraint(equalToConstant: 32),

            textField.leadingAnchor.constraint(equalTo: photoButton.trailingAnchor, constant: 4),
            textField.centerYAnchor.constraint(equalTo: pillView.centerYAnchor),

            micButton.leadingAnchor.constraint(equalTo: textField.trailingAnchor, constant: 4),
            micButton.centerYAnchor.constraint(equalTo: pillView.centerYAnchor),
            micButton.widthAnchor.constraint(equalToConstant: 32),

            sendButton.leadingAnchor.constraint(equalTo: micButton.trailingAnchor, constant: 4),
            sendButton.trailingAnchor.constraint(equalTo: pillView.trailingAnchor, constant: -6),
            sendButton.centerYAnchor.constraint(equalTo: pillView.centerYAnchor),
            sendButton.widthAnchor.constraint(equalToConstant: 32),
            sendButton.heightAnchor.constraint(equalToConstant: 32)
        ])
    }

    @objc private func promptApiKey() {
        let alert = UIAlertController(
            title: "Clave API de Gemini",
            message: "Pega tu clave de Google AI Studio (AIza...)",
            preferredStyle: .alert
        )
        alert.addTextField { tf in
            tf.placeholder = "AIzaSy..."
            tf.text = self.apiKey
            tf.isSecureTextEntry = true
        }
        alert.addAction(UIAlertAction(title: "Cancelar", style: .cancel))
        alert.addAction(UIAlertAction(title: "Guardar", style: .default) { _ in
            if let key = alert.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty {
                self.apiKey = key
                self.addWelcomeMessage()
            }
        })
        present(alert, animated: true)
    }

    @objc private func clearChat() {
        speechSynthesizer.stopSpeaking(at: .immediate)
        messages.removeAll()
        addWelcomeMessage()
    }

    @objc private func pickImageSource() {
        let sheet = UIAlertController(title: "Adjuntar imagen", message: nil, preferredStyle: .actionSheet)
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            sheet.addAction(UIAlertAction(title: "Tomar foto con cámara", style: .default) { _ in
                self.openPicker(.camera)
            })
        }
        sheet.addAction(UIAlertAction(title: "Elegir de la galería", style: .default) { _ in
            self.openPicker(.photoLibrary)
        })
        sheet.addAction(UIAlertAction(title: "Cancelar", style: .cancel))
        present(sheet, animated: true)
    }

    private func openPicker(_ source: UIImagePickerController.SourceType) {
        let picker = UIImagePickerController()
        picker.delegate = self
        picker.sourceType = source
        present(picker, animated: true)
    }

    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey : Any]) {
        picker.dismiss(animated: true)
        if let rawImage = info[.originalImage] as? UIImage {
            let resized = resizeImage(rawImage, maxDimension: 1024)
            selectedImage = resized
            imagePreviewView.image = resized
            previewHeightConstraint.constant = 80
            UIView.animate(withDuration: 0.2) { self.view.layoutIfNeeded() }
        }
    }

    @objc private func clearSelectedImage() {
        selectedImage = nil
        imagePreviewView.image = nil
        previewHeightConstraint.constant = 0
        UIView.animate(withDuration: 0.2) { self.view.layoutIfNeeded() }
    }

    private func resizeImage(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        let ratio = min(maxDimension / size.width, maxDimension / size.height)
        if ratio >= 1 { return image }
        let newSize = CGSize(width: size.width * ratio, height: size.height * ratio)
        UIGraphicsBeginImageContextWithOptions(newSize, false, 1.0)
        image.draw(in: CGRect(origin: .zero, size: newSize))
        let newImage = UIGraphicsGetImageFromCurrentImageContext() ?? image
        UIGraphicsEndImageContext()
        return newImage
    }

    private func requestPermissions() {
        SFSpeechRecognizer.requestAuthorization { _ in }
        AVAudioSession.sharedInstance().requestRecordPermission { _ in }
    }

    @objc private func toggleRecording() {
        if isRecording {
            stopRecording()
        } else {
            startRecording()
        }
    }

    private func startRecording() {
        speechSynthesizer.stopSpeaking(at: .immediate)
        recognitionTask?.cancel()
        recognitionTask = nil

        let audioSession = AVAudioSession.sharedInstance()
        try? audioSession.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker])
        try? audioSession.setActive(true, options: .notifyOthersOnDeactivation)

        recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
        guard let recognitionRequest = recognitionRequest else { return }
        recognitionRequest.shouldReportPartialResults = true

        let inputNode = audioEngine.inputNode
        recognitionTask = speechRecognizer?.recognitionTask(with: recognitionRequest) { [weak self] result, error in
            guard let self = self else { return }
            if let result = result {
                self.textField.text = result.bestTranscription.formattedString
            }
            if error != nil || (result?.isFinal ?? false) {
                self.stopRecording()
            }
        }

        let format = inputNode.outputFormat(forBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            self.recognitionRequest?.append(buffer)
        }

        audioEngine.prepare()
        try? audioEngine.start()

        isRecording = true
        micButton.setTitle("🔴", for: .normal)
        textField.placeholder = "Escuchando..."
    }

    private func stopRecording() {
        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }
        recognitionRequest?.endAudio()
        isRecording = false
        micButton.setTitle("🎙️", for: .normal)
        textField.placeholder = "Pregunta a Gemenis..."
    }

    private func speakText(_ text: String) {
        guard speakReplies else { return }
        speechSynthesizer.stopSpeaking(at: .immediate)

        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [])
        try? session.setActive(true)

        let clean = text
            .replacingOccurrences(of: "*", with: "")
            .replacingOccurrences(of: "#", with: "")
            .replacingOccurrences(of: "`", with: "")

        let utterance = AVSpeechUtterance(string: clean)
        utterance.voice = AVSpeechSynthesisVoice(language: "es-ES") ?? AVSpeechSynthesisVoice(language: "es-MX")
        utterance.rate = 0.52
        speechSynthesizer.speak(utterance)
    }

    @objc private func sendMessage() {
        if isRecording { stopRecording() }

        let typedText = textField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let attachedImg = selectedImage

        guard !typedText.isEmpty || attachedImg != nil else { return }
        guard !apiKey.isEmpty else {
            promptApiKey()
            return
        }

        let finalPrompt = typedText.isEmpty ? "Describe esta imagen en detalle." : typedText

        textField.text = ""
        clearSelectedImage()

        messages.append(ChatMessage(text: finalPrompt, isUser: true, image: attachedImg))
        messages.append(ChatMessage(text: "✦ Pensando...", isUser: false, image: nil))
        tableView.reloadData()
        scrollToBottom()

        callGeminiAPI(prompt: finalPrompt, image: attachedImg)
    }

    private func callGeminiAPI(prompt: String, image: UIImage?) {
        let model = "gemini-3.5-flash-lite" //
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent?key=\(apiKey)") else { return } //

        var parts: [[String: Any]] = [["text": prompt]]

        if let img = image, let jpegData = img.jpegData(compressionQuality: 0.75) {
            let base64String = jpegData.base64EncodedString()
            parts.append([
                "inline_data": [
                    "mime_type": "image/jpeg",
                    "data": base64String
                ]
            ])
        }

        let body: [String: Any] = [
            "contents": [
                ["role": "user", "parts": parts]
            ]
        ]

        guard let jsonData = try? JSONSerialization.data(withJSONObject: body) else { return }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = jsonData

        URLSession.shared.dataTask(with: request) { [weak self] data, _, error in
            DispatchQueue.main.async {
                guard let self = self else { return }
                var reply = "No pude conectarme con Gemenis."

                if let error = error {
                    reply = "Error de red: \(error.localizedDescription)"
                } else if let data = data,
                          let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    if let candidates = json["candidates"] as? [[String: Any]],
                       let content = candidates.first?["content"] as? [String: Any],
                       let resParts = content["parts"] as? [[String: Any]],
                       let text = resParts.first?["text"] as? String {
                        reply = text
                    } else if let errObj = json["error"] as? [String: Any],
                              let errMsg = errObj["message"] as? String {
                        reply = "Error de API: \(errMsg)"
                    }
                }

                self.messages[self.messages.count - 1] = ChatMessage(text: reply, isUser: false, image: nil)
                self.tableView.reloadData()
                self.scrollToBottom()
                self.speakText(reply)
            }
        }.resume()
    }

    private func scrollToBottom() {
        guard !messages.isEmpty else { return }
        let idx = IndexPath(row: messages.count - 1, section: 0)
        tableView.scrollToRow(at: idx, at: .bottom, animated: true)
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return messages.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "GemenisBubbleCell", for: indexPath) as! GemenisBubbleCell
        cell.configure(with: messages[indexPath.row])
        return cell
    }

    private func setupKeyboardObservers() {
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardWillChange(_:)), name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
    }

    @objc private func keyboardWillChange(_ notification: Notification) {
        guard let info = notification.userInfo,
              let endFrame = info[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
        let keyboardHeight = view.frame.height - endFrame.origin.y
        bottomConstraint.constant = keyboardHeight > 0 ? -keyboardHeight + view.safeAreaInsets.bottom : 0
        view.layoutIfNeeded()
    }
}

class GemenisBubbleCell: UITableViewCell {
    private let bubbleView = UIView()
    private let attachedImageView = UIImageView()
    private let messageLabel = UILabel()

    private var leadingConstraint: NSLayoutConstraint!
    private var trailingConstraint: NSLayoutConstraint!
    private var imageHeightConstraint: NSLayoutConstraint!

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        bubbleView.translatesAutoresizingMaskIntoConstraints = false
        bubbleView.layer.cornerRadius = 18
        contentView.addSubview(bubbleView)

        attachedImageView.translatesAutoresizingMaskIntoConstraints = false
        attachedImageView.contentMode = .scaleAspectFill
        attachedImageView.layer.cornerRadius = 12
        attachedImageView.clipsToBounds = true
        bubbleView.addSubview(attachedImageView)

        messageLabel.translatesAutoresizingMaskIntoConstraints = false
        messageLabel.numberOfLines = 0
        messageLabel.font = .systemFont(ofSize: 15.5)
        bubbleView.addSubview(messageLabel)

        leadingConstraint = bubbleView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12)
        trailingConstraint = bubbleView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12)
        imageHeightConstraint = attachedImageView.heightAnchor.constraint(equalToConstant: 0)

        NSLayoutConstraint.activate([
            bubbleView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 6),
            bubbleView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -6),
            bubbleView.widthAnchor.constraint(lessThanOrEqualTo: contentView.widthAnchor, multiplier: 0.82),

            attachedImageView.topAnchor.constraint(equalTo: bubbleView.topAnchor, constant: 8),
            attachedImageView.leadingAnchor.constraint(equalTo: bubbleView.leadingAnchor, constant: 8),
            attachedImageView.trailingAnchor.constraint(equalTo: bubbleView.trailingAnchor, constant: -8),
            attachedImageView.widthAnchor.constraint(lessThanOrEqualToConstant: 210),
            imageHeightConstraint,

            messageLabel.topAnchor.constraint(equalTo: attachedImageView.bottomAnchor, constant: 6),
            messageLabel.bottomAnchor.constraint(equalTo: bubbleView.bottomAnchor, constant: -11),
            messageLabel.leadingAnchor.constraint(equalTo: bubbleView.leadingAnchor, constant: 14),
            messageLabel.trailingAnchor.constraint(equalTo: bubbleView.trailingAnchor, constant: -14)
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    func configure(with message: ChatMessage) {
        messageLabel.text = message.text

        if let img = message.image {
            attachedImageView.image = img
            imageHeightConstraint.constant = 150
        } else {
            attachedImageView.image = nil
            imageHeightConstraint.constant = 0
        }

        if message.isUser {
            bubbleView.backgroundColor = UIColor(red: 0.21, green: 0.37, blue: 0.72, alpha: 1.0)
            messageLabel.textColor = .white
            leadingConstraint.isActive = false
            trailingConstraint.isActive = true
        } else {
            bubbleView.backgroundColor = UIColor(red: 0.14, green: 0.145, blue: 0.16, alpha: 1.0)
            messageLabel.textColor = UIColor(white: 0.94, alpha: 1.0)
            trailingConstraint.isActive = false
            leadingConstraint.isActive = true
        }
    }
}
