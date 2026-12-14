import Foundation

enum FeatureFlags {
    static let zeppSync: Bool = {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }()

    /// Tela "Relógio Garmin" em Ajustes. Só em builds de desenvolvimento até o app Connect IQ ser
    /// aprovado na loja da Garmin (sem ele publicado, não há como parear).
    static let garminWatchSync: Bool = {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }()

    /// Página do app Athly na Connect IQ Store, preenchida quando a loja aprovar o app.
    static let garminStoreURL: URL? = nil
}
