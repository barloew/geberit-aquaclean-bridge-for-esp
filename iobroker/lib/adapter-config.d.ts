// The adapter's settings (io-package.json → native), for type checking.
declare global {
    namespace ioBroker {
        interface AdapterConfig {
            host: string;
            port: number;
            key: string;
            advanced: boolean;
            cleanup: boolean;
        }
    }
}

export {};
