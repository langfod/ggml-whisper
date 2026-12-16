# These 32-bit architectures have no built-in manifest platform identifier.
if("vulkan" IN_LIST FEATURES AND VCPKG_TARGET_ARCHITECTURE MATCHES "^(armv7k|arm64_32|riscv32|loongarch32)$")
    message(FATAL_ERROR "ggml[vulkan] requires a 64-bit target.")
endif()

vcpkg_from_github(
    OUT_SOURCE_PATH SOURCE_PATH
    REPO ggml-org/ggml
    REF v${VERSION}
    SHA512 39a1c100b138ad34c4a7b2b38a3ca5e68877072555b5b663693b53aa10a4abc2889625143d16ada24cb5f8b69ccafa377aa8f7b0b443725c782d46f4a690631b
    HEAD_REF master
    PATCHES
        patches/cmake-config.diff
        patches/max-name.diff
        patches/pkgconfig.diff
        patches/relax-link-options.diff
        patches/vulkan-shaders-gen.diff
        patches/vulkan-queue-fetch.diff
        patches/fused_snake.diff
        patches/cuda-fattn-mask-shared.diff
        patches/cuda-conv2d-simt.diff
        patches/vulkan-snake.diff
)
        # cpu: add fused snake activation (mul -> sin -> sqr -> mul -> add)
        # https://github.com/ServeurpersoCom/ggml/commit/50e7934d92f398c8c1167f2aa62a0212c5de18da

        # cuda: flash-attn mask lookup for a mask shared across Q sequences
        # https://github.com/ServeurpersoCom/ggml/commit/362e2f3bb6331d8387a0f13f0f67a7f7743bdcc3

        # cuda: conv2d uses SIMT whenever no MMA path is available
        # https://github.com/ServeurpersoCom/ggml/commit/e6b59ff2f127a23b775cb4c3d7e373c131e3aa56

        # vulkan: snake dispatches over flat element index with fastdiv channel lookup
        # https://github.com/ServeurpersoCom/ggml/commit/9b044a1dabb929ba14444fab3fdff5ddebe067ee

vcpkg_replace_string("${SOURCE_PATH}/src/ggml-cpu/CMakeLists.txt"
    "target_compile_options(\${GGML_CPU_FEATS_NAME} PRIVATE -fno-lto)"
    "target_compile_options(\${GGML_CPU_FEATS_NAME} PRIVATE $<IF:$<CXX_COMPILER_ID:MSVC>,/GL-,-fno-lto>)"
)

vcpkg_check_features(OUT_FEATURE_OPTIONS FEATURE_OPTIONS
    FEATURES
        blas     GGML_BLAS
        cuda     GGML_CUDA
        metal    GGML_METAL
        opencl   GGML_OPENCL
        openmp   GGML_OPENMP
        vulkan   GGML_VULKAN
)

if("blas" IN_LIST FEATURES)
    vcpkg_find_acquire_program(PKGCONFIG)
    list(APPEND FEATURE_OPTIONS
        "-DCMAKE_REQUIRE_FIND_PACKAGE_BLAS=ON" # workaround message(ERROR ...)
        "-DPKG_CONFIG_EXECUTABLE=${PKGCONFIG}"
    )
endif()

if("cuda" IN_LIST FEATURES)
    vcpkg_find_cuda(OUT_CUDA_TOOLKIT_ROOT cuda_toolkit_root)
    list(APPEND FEATURE_OPTIONS
        "-DCMAKE_CUDA_COMPILER=${NVCC}"
        "-DCUDAToolkit_ROOT=${cuda_toolkit_root}"
    )
endif()

if("opencl" IN_LIST FEATURES)
    vcpkg_find_acquire_program(PYTHON3)
    list(APPEND FEATURE_OPTIONS
        "-DPython3_EXECUTABLE=${PYTHON3}"
    )
endif()

if(VCPKG_TARGET_IS_WINDOWS AND NOT VCPKG_TARGET_IS_MINGW AND VCPKG_TARGET_ARCHITECTURE STREQUAL "arm64")
    message(STATUS "The CPU backend is not supported for arm64 with MSVC.")
    list(APPEND FEATURE_OPTIONS
        "-DGGML_CPU=OFF"
    )
    if(FEATURES STREQUAL "core")
        message(WARNING "No backend enabled!")
    endif()
endif()

if("vulkan" IN_LIST FEATURES AND VCPKG_CROSSCOMPILING)
    list(APPEND FEATURE_OPTIONS
        "-DVulkan_GLSLC_EXECUTABLE=${CURRENT_HOST_INSTALLED_DIR}/tools/shaderc/glslc${VCPKG_HOST_EXECUTABLE_SUFFIX}"
        "-DVULKAN_SHADERS_GEN_EXECUTABLE=${CURRENT_HOST_INSTALLED_DIR}/tools/${PORT}/vulkan-shaders-gen${VCPKG_HOST_EXECUTABLE_SUFFIX}"
    )
endif()

string(COMPARE EQUAL "${VCPKG_LIBRARY_LINKAGE}" "static"  GGML_STATIC)

vcpkg_cmake_configure(
    SOURCE_PATH "${SOURCE_PATH}"
    OPTIONS
        -DGGML_STATIC=${GGML_STATIC}
        -DGGML_CCACHE=OFF
        -DGGML_OPENCL_ADRENO_BIN_KERNELS_FETCH=OFF
        -DGGML_BUILD_NUMBER=1
        -DGGML_BUILD_TESTS=OFF
        -DGGML_BUILD_EXAMPLES=OFF
        -DGGML_HIP=OFF
        -DGGML_SYCL=OFF
        -DGGML_NATIVE=OFF
        -DGGML_CUDA_GRAPHS=ON
        -DGGML_CPU_ALL_VARIANTS=ON
        -DGGML_BACKEND_DL=ON
        -DGGML_MAX_NAME=64
        ${FEATURE_OPTIONS}
    MAYBE_UNUSED_VARIABLES
        PKG_CONFIG_EXECUTABLE
)

vcpkg_cmake_install()
vcpkg_copy_pdbs()
vcpkg_cmake_config_fixup(PACKAGE_NAME ggml CONFIG_PATH "lib/cmake/ggml")
vcpkg_fixup_pkgconfig()

if(VCPKG_LIBRARY_LINKAGE STREQUAL "dynamic")
    vcpkg_replace_string("${CURRENT_PACKAGES_DIR}/include/ggml.h" "#ifdef GGML_SHARED" "#if 1")
    vcpkg_replace_string("${CURRENT_PACKAGES_DIR}/include/ggml-backend.h" "#ifdef GGML_BACKEND_SHARED" "#if 1")
endif()

if("vulkan" IN_LIST FEATURES AND NOT VCPKG_CROSSCOMPILING)
    vcpkg_copy_tools(TOOL_NAMES vulkan-shaders-gen AUTO_CLEAN)
endif()

file(REMOVE_RECURSE "${CURRENT_PACKAGES_DIR}/debug/include")
file(REMOVE_RECURSE "${CURRENT_PACKAGES_DIR}/debug/share")

vcpkg_install_copyright(FILE_LIST "${SOURCE_PATH}/LICENSE")
# LOCAL_CUDA_TOOLKIT: v13.5
