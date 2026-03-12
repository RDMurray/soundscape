//
//  DataContractRegistry.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//

import Foundation

@MainActor
private struct DataContractDefaults {
    let spatialRead: SpatialReadContract
    let spatialWriteFactory: (SpatialReadContract) -> SpatialWriteContract
    let spatialMaintenanceWriteFactory: (SpatialReadContract) -> SpatialMaintenanceWriteContract
}

@MainActor
private struct DataContractConfiguration {
    let spatialRead: SpatialReadContract?
    let spatialWrite: SpatialWriteContract?
    let spatialMaintenanceWrite: SpatialMaintenanceWriteContract?
}

@MainActor
private struct ResolvedDataContracts {
    let spatialRead: SpatialReadContract
    let spatialWrite: SpatialWriteContract
    let spatialMaintenanceWrite: SpatialMaintenanceWriteContract
}

@MainActor
enum DataContractRegistry {
    private static var installedDefaults: DataContractDefaults?
    private static var configuredContracts: DataContractConfiguration?

    static var spatialRead: SpatialReadContract {
        activeContracts.spatialRead
    }

    static var spatialWrite: SpatialWriteContract {
        activeContracts.spatialWrite
    }

    static var spatialMaintenanceWrite: SpatialMaintenanceWriteContract {
        activeContracts.spatialMaintenanceWrite
    }

    static func installDefaults(
        spatialRead: SpatialReadContract,
        spatialWriteFactory: @escaping (SpatialReadContract) -> SpatialWriteContract,
        spatialMaintenanceWriteFactory: @escaping (SpatialReadContract) -> SpatialMaintenanceWriteContract
    ) {
        let defaults = DataContractDefaults(spatialRead: spatialRead,
                                            spatialWriteFactory: spatialWriteFactory,
                                            spatialMaintenanceWriteFactory: spatialMaintenanceWriteFactory)
        installedDefaults = defaults
        configuredContracts = nil
    }

    static func configure(
        spatialRead: SpatialReadContract,
        spatialWrite: SpatialWriteContract? = nil,
        spatialMaintenanceWrite: SpatialMaintenanceWriteContract? = nil
    ) {
        configuredContracts = DataContractConfiguration(spatialRead: spatialRead,
                                                        spatialWrite: spatialWrite,
                                                        spatialMaintenanceWrite: spatialMaintenanceWrite)
    }

    static func resetForTesting() {
        configuredContracts = nil
    }

    private static var activeContracts: ResolvedDataContracts {
        let defaults = requireInstalledDefaults()
        let spatialRead = configuredContracts?.spatialRead ?? defaults.spatialRead

        return ResolvedDataContracts(
            spatialRead: spatialRead,
            spatialWrite: configuredContracts?.spatialWrite ?? defaults.spatialWriteFactory(spatialRead),
            spatialMaintenanceWrite: configuredContracts?.spatialMaintenanceWrite ?? defaults.spatialMaintenanceWriteFactory(spatialRead)
        )
    }

    private static func requireInstalledDefaults() -> DataContractDefaults {
        guard let installedDefaults else {
            preconditionFailure("DataContractRegistry defaults were used before installation")
        }

        return installedDefaults
    }
}
