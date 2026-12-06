import Foundation

/// Execution kinds are separate claims, never inferred from architecture or capacity.
public enum WorkKind: String, Codable, Sendable, CaseIterable {
    case simulatorUnit, simulatorUI, localPointerUI, attachedPhysicalDevice
}

public struct SimulatorCapability: Codable, Sendable, Equatable {
    public let runtimeIdentifier: String
    public let runtimeBuild: String
    public let modelIdentifiers: [String]
    public init(runtimeIdentifier: String, runtimeBuild: String, modelIdentifiers: [String]) {
        self.runtimeIdentifier = runtimeIdentifier; self.runtimeBuild = runtimeBuild
        self.modelIdentifiers = modelIdentifiers
    }
}

public struct ResourceCapacity: Codable, Sendable, Equatable {
    public let poolKind: String
    public let count: UInt32
    public init(poolKind: String, count: UInt32) { self.poolKind = poolKind; self.count = count }
}

/// Exact reported values. Eligibility, live inventory and admission belong to later owners.
public struct WorkerCapabilities: Codable, Sendable, Equatable {
    public let architecture: String
    public let operatingSystemVersion: String
    public let operatingSystemBuild: String
    public let xcodeVersion: String
    public let xcodeBuild: String
    public let simulators: [SimulatorCapability]
    public let verifierVersion: String
    public let protocolVersion: ProtocolVersion
    public let availableStorageBytes: UInt64
    public let capacities: [ResourceCapacity]
    public let allowedWorkKinds: [WorkKind]
    public init(architecture: String, operatingSystemVersion: String, operatingSystemBuild: String,
                xcodeVersion: String, xcodeBuild: String, simulators: [SimulatorCapability],
                verifierVersion: String, protocolVersion: ProtocolVersion, availableStorageBytes: UInt64,
                capacities: [ResourceCapacity], allowedWorkKinds: [WorkKind]) {
        self.architecture = architecture; self.operatingSystemVersion = operatingSystemVersion
        self.operatingSystemBuild = operatingSystemBuild; self.xcodeVersion = xcodeVersion
        self.xcodeBuild = xcodeBuild; self.simulators = simulators; self.verifierVersion = verifierVersion
        self.protocolVersion = protocolVersion; self.availableStorageBytes = availableStorageBytes
        self.capacities = capacities; self.allowedWorkKinds = allowedWorkKinds
    }
}
