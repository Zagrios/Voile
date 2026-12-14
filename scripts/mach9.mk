# Use the source list and export definitions of Voile's patched Proton.
# Wine's SDK supplies the ABI and import libraries. The Wine submodule
# provides the private headers wine/list.h and wine/asm.h missing from it.
include $(PROTON)/lsteamclient/Makefile.in
client := $(filter %.c,$(SOURCES))
unix := $(filter %.cpp,$(SOURCES))
common := -I$(SDK)/include -I$(SDK)/include/wine/windows -I$(WINE)/include -D__WINESRC__ \
          -O2 -fno-strict-aliasing -Wno-pragma-pack -Wno-macro-redefined
pe := -nostdinc -I$(SDK)/include/wine/msvcrt $(common) -D__WINE_PE_BUILD -D__STDC__ \
      -ffunction-sections -fms-hotpatch -fno-omit-frame-pointer --no-default-config -fasync-exceptions
link := -Wl,--wine-builtin --no-default-config --winebuild $(SDK)/bin/winebuild -nodefaultlibs
libs := -lwinecrt0 -lcompiler-rt -lucrtbase -lkernel32 -lntdll
vpath %.c $(PROTON)/lsteamclient:$(PROTON)/steam_helper

all: $(BRIDGE)/aarch64-unix/lsteamclient.so \
     $(foreach arch,aarch64 i386,$(addprefix $(BRIDGE)/$(arch)-windows/,steam.exe lsteamclient.dll))

$(BRIDGE)/aarch64-unix/lsteamclient.so: $(unix:.cpp=.o)
	/usr/bin/clang++ -arch arm64 -dynamiclib -install_name @rpath/lsteamclient.so \
	    -Wl,-rpath,@loader_path/../../lib/wine/aarch64-unix -o $@ $^ $(SDK)/lib/wine/aarch64-unix/ntdll.so

%.o: $(PROTON)/lsteamclient/%.cpp
	/usr/bin/clang++ -arch arm64 -std=c++17 -include string.h -include wchar.h -DNOMINMAX \
	    -DWINE_UNIX_LIB -DIS_WOW64_BUILD -fvisibility=hidden $(common) $(EXTRADEFS) -c $< -o $@

# ARM64X combines native ARM64 and ARM64EC objects in one PE file.
define compile
$(1)-%.o: %.c
	clang -target $(1)-windows $(pe) $$(if $$(filter-out steam.c,$$(<F)),$(EXTRADEFS)) -c $$< -o $$@
endef
$(foreach arch,i686 aarch64 arm64ec,$(eval $(call compile,$(arch))))

define windows
$(BRIDGE)/$(1)-windows/steam.exe: $(addsuffix -steam.o,$(2))
	winegcc -o $$@ -b $(3) $(link) -L$(SDK)/lib/wine/$(1)-windows -mwindows $$^ \
	    -luser32 -ladvapi32 -lshlwapi -lshell32 -lmsi -lole32 $(libs)

$(BRIDGE)/$(1)-windows/lsteamclient.dll: $(PROTON)/lsteamclient/lsteamclient.spec \
    $(foreach arch,$(2),$(addprefix $(arch)-,$(client:.c=.o)))
	winegcc -o $$@ -b $(3) $(link) -L$(SDK)/lib/wine/$(1)-windows -shared $$^ \
	    $(addprefix -l,$(IMPORTS)) $(libs)
endef
$(eval $(call windows,i386,i686,i686-windows))
$(eval $(call windows,aarch64,aarch64 arm64ec,arm64ec-windows -marm64x))
